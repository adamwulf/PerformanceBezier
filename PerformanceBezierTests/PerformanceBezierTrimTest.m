//
//  PerformanceBezierTrimTest.m
//  PerformanceBezierTests
//
//  Created by Adam Wulf on 5/14/20.
//  Copyright © 2020 Milestone Made. All rights reserved.
//

#import <XCTest/XCTest.h>
#import "PerformanceBezierAbstractTest.h"

@interface PerformanceBezierTrimTest : PerformanceBezierAbstractTest

@end

@implementation PerformanceBezierTrimTest

- (UIBezierPath *)mixedPath
{
    UIBezierPath *path = [UIBezierPath bezierPath];
    [path moveToPoint:CGPointMake(-20, 20)];
    [path addLineToPoint:CGPointMake(10, 20)];
    [path addQuadCurveToPoint:CGPointMake(100, 20) controlPoint:CGPointMake(40, 110)];
    [path addCurveToPoint:CGPointMake(220, 20) controlPoint1:CGPointMake(130, -60) controlPoint2:CGPointMake(190, 100)];
    [path addLineToPoint:CGPointMake(220, 70)];
    return path;
}

// Expanded Bernstein polynomials for the two original curves in mixedPath.
static CGPoint quadraticPoint(CGFloat t)
{
    return CGPointMake(10 + 60 * t + 30 * t * t, 20 + 180 * t * (1 - t));
}

static CGPoint cubicPoint(CGFloat t)
{
    return CGPointMake(100 + 90 * t + 90 * t * t - 60 * t * t * t, 20 - 240 * t * (1 - t) * (1 - 2 * t));
}

- (void)samplePath:(UIBezierPath *)path element:(NSInteger)index fromT:(CGFloat)start toT:(CGFloat)end check:(void (^)(CGFloat t, CGPoint actual))check
{
    if (path.elementCount <= index) {
        XCTFail(@"Missing curve at element %ld for t in [%g, %g]", (long)index, start, end);
        return;
    }

    CGPoint bezier[4];
    [path fillBezier:bezier forElement:index];
    // Two interior samples distinguish cubics that share endpoints and a midpoint.
    for (int i = 0; i <= 3; i++) {
        CGFloat u = i / 3.0;
        CGFloat t = start + u * (end - start);
        check(t, [UIBezierPath pointAtT:u forBezier:bezier]);
    }
}

- (void)assertPath:(UIBezierPath *)path element:(NSInteger)index follows:(CGPoint (*)(CGFloat))curve fromT:(CGFloat)start toT:(CGFloat)end
{
    [self samplePath:path element:index fromT:start toT:end check:^(CGFloat t, CGPoint actual) {
        CGPoint expected = curve(t);
        XCTAssertEqualWithAccuracy(hypot(actual.x - expected.x, actual.y - expected.y), 0, 1e-5,
                                   @"Element %ld at original t=%g: expected %@, got %@", (long)index, t, NSStringFromCGPoint(expected), NSStringFromCGPoint(actual));
    }];
}

static XCTExpectedFailureOptions *expectAssertionOnlyIf(BOOL matchesKnownBug)
{
    XCTExpectedFailureOptions *options = [XCTExpectedFailureOptions new];
    options.strict = YES;
    options.issueMatcher = ^BOOL(XCTIssue *issue) {
        return matchesKnownBug && issue.type == XCTIssueTypeAssertionFailure;
    };
    return options;
}

- (void)testTrimInteriorOfQuadratic
{
    UIBezierPath *path = [self mixedPath];
    UIBezierPath *slice = [path bezierPathByTrimmingElement:2 fromTValue:0.2 toTValue:0.75];

    XCTAssertTrue(CGPathEqualToPath(path.CGPath, self.mixedPath.CGPath));
    XCTAssertNotNil(slice);
    NSInteger count = slice.elementCount;
    BOOL emptySlice = slice != nil && count == 0 && CGPathIsEmpty(slice.CGPath);
    XCTExpectFailureWithOptionsInBlock(@"Range trimming skips the selected quadratic and returns an empty path.", expectAssertionOnlyIf(emptySlice), ^{
        XCTAssertEqual(count, 2, @"Expected a move and the quadratic interval [0.2, 0.75] at element 2");
    });
    if (count == 2) {
        [self assertPath:slice element:1 follows:quadraticPoint fromT:0.2 toT:0.75];
    }
}

- (void)testTrimInteriorOfCubicAfterQuadratic
{
    UIBezierPath *path = [self mixedPath];
    UIBezierPath *slice = [path bezierPathByTrimmingElement:3 fromTValue:0.15 toTValue:0.8];

    XCTAssertEqual(slice.elementCount, 2, @"Only the selected curve and its starting move should remain");
    XCTAssertTrue(CGPathEqualToPath(path.CGPath, self.mixedPath.CGPath));
    NSMutableArray<NSString *> *mismatches = [NSMutableArray array];
    __block NSUInteger staleStartSamples = 0;
    [self samplePath:slice element:1 fromT:0.15 toT:0.8 check:^(CGFloat t, CGPoint actual) {
        CGPoint expected = cubicPoint(t);
        XCTAssertEqualWithAccuracy(actual.y, expected.y, 1e-5, @"Cubic at original t=%g", t);
        XCTAssertTrue(isfinite(actual.x), @"Nonfinite cubic x at original t=%g", t);
        // Only the start point changes, with Bernstein weight (1 - t)^3.
        CGFloat staleX = expected.x - 90 * pow(1 - t, 3);
        if (fabs(actual.x - staleX) <= 1e-5) {
            staleStartSamples++;
        }
        if (fabs(actual.x - expected.x) > 1e-5) {
            [mismatches addObject:[NSString stringWithFormat:@"t=%g expected x=%g, got %g", t, expected.x, actual.x]];
        }
    }];
    XCTExpectFailureWithOptionsInBlock(@"Range trimming ignores the preceding quadratic endpoint (100, 20) and starts the cubic at (10, 20).", expectAssertionOnlyIf(staleStartSamples == 4), ^{
        XCTAssertEqual(mismatches.count, 0, @"%@", [mismatches componentsJoinedByString:@"\n"]);
    });
}

static CGFloat pathLength(UIBezierPath *path)
{
    return [path lengthOfPathThroughElement:path.elementCount - 1 withAcceptableError:0.001];
}

- (void)testSplitMixedPathInsideQuadraticAndCubic
{
    for (NSInteger index = 2; index <= 3; index++) {
        UIBezierPath *path = [self mixedPath];
        CGFloat length = pathLength(path);
        CGFloat t = 0.35;
        UIBezierPath *prefix = [path bezierPathByTrimmingToElement:index andTValue:t];
        UIBezierPath *suffix = [path bezierPathByTrimmingFromElement:index andTValue:t];

        CGPoint (*curve)(CGFloat) = index == 2 ? quadraticPoint : cubicPoint;
        [self assertPath:prefix element:index follows:curve fromT:0 toT:t];
        [self assertPath:suffix element:1 follows:curve fromT:t toT:1];
        if (index == 2) {
            [self assertPath:suffix element:2 follows:cubicPoint fromT:0 toT:1];
        } else {
            [self assertPath:prefix element:2 follows:quadraticPoint fromT:0 toT:1];
        }
        XCTAssertTrue(CGPointEqualToPoint(prefix.firstPoint, CGPointMake(-20, 20)));
        XCTAssertTrue(CGPointEqualToPoint(suffix.lastPoint, CGPointMake(220, 70)));
        XCTAssertEqualWithAccuracy(pathLength(prefix) + pathLength(suffix), length, 0.01);
        XCTAssertTrue(CGPathEqualToPath(path.CGPath, self.mixedPath.CGPath));
    }
}

- (void)testTrimFromWholeCubicAfterQuadratic
{
    UIBezierPath *path = [self mixedPath];
    UIBezierPath *suffix = [path bezierPathByTrimmingFromElement:3];

    [self assertPath:suffix element:1 follows:cubicPoint fromT:0 toT:1];
    XCTAssertTrue(CGPointEqualToPoint(suffix.lastPoint, CGPointMake(220, 70)));
    XCTAssertTrue(CGPathEqualToPath(path.CGPath, self.mixedPath.CGPath));
}

- (void)testTrimFromElement
{
    UIBezierPath* simplePath = [UIBezierPath bezierPath];
    [simplePath setLineWidth:10];
    [simplePath moveToPoint:CGPointMake(100, 100)];
    [simplePath addLineToPoint:CGPointMake(200, 100)];
    [simplePath addLineToPoint:CGPointMake(200, 99)];

    UIBezierPath* trimmedPath = [UIBezierPath bezierPath];
    [trimmedPath setLineWidth:10];
    [trimmedPath moveToPoint:CGPointMake(200, 100)];
    [trimmedPath addLineToPoint:CGPointMake(200, 99)];

    XCTAssertEqualObjects([simplePath bezierPathByTrimmingFromElement:2], trimmedPath);
}

- (void)testTrimClosedElement
{
    UIBezierPath *path = [UIBezierPath bezierPath];
    [path moveToPoint:CGPointMake(0, 0)];
    [path addLineToPoint:CGPointMake(100, 0)];
    [path addLineToPoint:CGPointMake(-100, 50)];
    [path addLineToPoint:CGPointMake(100, 100)];
    [path addLineToPoint:CGPointMake(0, 100)];
    [path closePath];

    UIBezierPath *slice = [path bezierPathByTrimmingFromElement:5 andTValue:0.75];

    UIBezierPath *key = [UIBezierPath bezierPath];
    [key moveToPoint:CGPointMake(0, 25)];
    [key addLineToPoint:CGPointMake(0, 0)];

    XCTAssert([slice isEqualToBezierPath:key withAccuracy:0.00001]);
}

- (void)testTrimClosedElement2
{
    UIBezierPath *path = [UIBezierPath bezierPath];
    [path moveToPoint:CGPointMake(0, 0)];
    [path addLineToPoint:CGPointMake(100, 0)];
    [path addLineToPoint:CGPointMake(-100, 50)];
    [path addLineToPoint:CGPointMake(100, 100)];
    [path addLineToPoint:CGPointMake(0, 100)];
    [path closePath];

    UIBezierPath *slice = [path bezierPathByTrimmingToElement:5 andTValue:0.75];

    UIBezierPath *key = [UIBezierPath bezierPath];
    [key moveToPoint:CGPointMake(0, 0)];
    [key addLineToPoint:CGPointMake(100, 0)];
    [key addLineToPoint:CGPointMake(-100, 50)];
    [key addLineToPoint:CGPointMake(100, 100)];
    [key addLineToPoint:CGPointMake(0, 100)];
    [key addLineToPoint:CGPointMake(0, 25)];

    XCTAssert([slice isEqualToBezierPath:key withAccuracy:0.00001]);
}

- (void)testTrimClosedElement3
{
    UIBezierPath *path = [UIBezierPath bezierPath];
    [path moveToPoint:CGPointMake(0, 0)];
    [path addQuadCurveToPoint:CGPointMake(100, 100) controlPoint:CGPointMake(100, 0)];

    UIBezierPath *slice = [path bezierPathByTrimmingToElement:1 andTValue:0.75];

    UIBezierPath *key = [UIBezierPath bezierPath];
    [key moveToPoint:CGPointMake(0, 0)];
    [key addCurveToPoint:CGPointMake(93.75, 56.25) controlPoint1:CGPointMake(50, 0) controlPoint2:CGPointMake(81.25, 18.75)];

    XCTAssert([slice isEqualToBezierPath:key withAccuracy:0.00001]);
}

@end
