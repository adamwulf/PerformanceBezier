//
//  PerformanceBezierTrimTest.m
//  PerformanceBezierTests
//
//  Created by Adam Wulf on 5/14/20.
//  Copyright © 2020 Milestone Made. All rights reserved.
//

#import <XCTest/XCTest.h>
#import <math.h>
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
    XCTAssertEqual(slice.elementCount, 2, @"Expected a move and the quadratic interval [0.2, 0.75] at element 2");
    if (slice.elementCount == 2) {
        [self assertPath:slice element:1 follows:quadraticPoint fromT:0.2 toT:0.75];
    }
}

- (void)testTrimInteriorOfCubicAfterQuadratic
{
    UIBezierPath *path = [self mixedPath];
    UIBezierPath *slice = [path bezierPathByTrimmingElement:3 fromTValue:0.15 toTValue:0.8];

    [self assertPath:slice element:1 follows:cubicPoint fromT:0.15 toT:0.8];
    XCTAssertEqual(slice.elementCount, 2, @"Only the selected curve and its starting move should remain");
    XCTAssertTrue(CGPathEqualToPath(path.CGPath, self.mixedPath.CGPath));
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

- (void)assertDegenerateTrim:(UIBezierPath *)path atPoint:(CGPoint)point elementType:(CGPathElementType)elementType
{
    __block NSUInteger elementCount = 0;
    [path iteratePathWithBlock:^(CGPathElement element, NSUInteger index) {
        elementCount++;
        CGPathElementType expectedType = index == 0 ? kCGPathElementMoveToPoint : elementType;
        XCTAssertEqual(element.type, expectedType);
        if (element.type != expectedType) {
            return;
        }
        NSUInteger pointCount = element.type == kCGPathElementAddCurveToPoint ? 3 : 1;
        for (NSUInteger i = 0; i < pointCount; i++) {
            XCTAssertTrue(isfinite(element.points[i].x));
            XCTAssertTrue(isfinite(element.points[i].y));
            XCTAssertEqualWithAccuracy(element.points[i].x, point.x, 0.00001);
            XCTAssertEqualWithAccuracy(element.points[i].y, point.y, 0.00001);
        }
    }];
    XCTAssertEqual(elementCount, 2u);
}

- (void)testTrimLineEqualTValues
{
    UIBezierPath *path = [UIBezierPath bezierPath];
    CGPoint start = CGPointMake(10, -20);
    [path moveToPoint:start];
    [path addLineToPoint:CGPointMake(90, 60)];

    [self assertDegenerateTrim:[path bezierPathByTrimmingElement:1 fromTValue:0 toTValue:0]
                       atPoint:start
                   elementType:kCGPathElementAddLineToPoint];
    [self assertDegenerateTrim:[path bezierPathByTrimmingElement:1 fromTValue:0.5 toTValue:0.5]
                       atPoint:CGPointMake(50, 20)
                   elementType:kCGPathElementAddLineToPoint];
}

- (void)testTrimCubicEqualTValues
{
    UIBezierPath *path = [UIBezierPath bezierPath];
    [path moveToPoint:CGPointMake(10, -20)];
    [path addCurveToPoint:CGPointMake(90, 20) controlPoint1:CGPointMake(30, 60) controlPoint2:CGPointMake(70, -60)];

    [self assertDegenerateTrim:[path bezierPathByTrimmingElement:1 fromTValue:0.5 toTValue:0.5]
                       atPoint:CGPointMake(50, 0)
                   elementType:kCGPathElementAddCurveToPoint];
}

- (void)testTrimCubicZeroRangeAtStart
{
    UIBezierPath *path = [UIBezierPath bezierPath];
    CGPoint start = CGPointMake(10, -20);
    [path moveToPoint:start];
    [path addCurveToPoint:CGPointMake(90, 20) controlPoint1:CGPointMake(30, 60) controlPoint2:CGPointMake(70, -60)];

    [self assertDegenerateTrim:[path bezierPathByTrimmingElement:1 fromTValue:0 toTValue:0]
                       atPoint:start
                   elementType:kCGPathElementAddCurveToPoint];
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

- (UIBezierPath *)pathWithClosedSecondSubpath
{
    UIBezierPath *path = [UIBezierPath bezierPath];
    [path moveToPoint:CGPointMake(-50, 10)];
    [path addLineToPoint:CGPointMake(-30, 20)];
    [path moveToPoint:CGPointMake(20, 30)];
    [path addLineToPoint:CGPointMake(60, -10)];
    [path addLineToPoint:CGPointMake(100, 70)];
    [path closePath];
    return path;
}

- (void)assertTrimOfPath:(UIBezierPath *)path element:(NSInteger)index startsAt:(CGPoint)start endsAt:(CGPoint)end
{
    CGPathRef original = CGPathCreateCopy(path.CGPath);
    UIBezierPath *slice = [path bezierPathByTrimmingElement:index fromTValue:0.25 toTValue:0.625];
    XCTAssertTrue(CGPathEqualToPath(path.CGPath, original));
    CGPathRelease(original);

    XCTAssertEqual(slice.elementCount, 2);
    if (slice.elementCount != 2) {
        return;
    }
    CGPoint movePoints[3] = {0}, linePoints[3] = {0};
    XCTAssertEqual([slice elementAtIndex:0 associatedPoints:movePoints].type, kCGPathElementMoveToPoint);
    XCTAssertEqual([slice elementAtIndex:1 associatedPoints:linePoints].type, kCGPathElementAddLineToPoint);
    XCTAssertEqualWithAccuracy(movePoints[0].x, start.x, 0.00001);
    XCTAssertEqualWithAccuracy(movePoints[0].y, start.y, 0.00001);
    XCTAssertEqualWithAccuracy(linePoints[0].x, end.x, 0.00001);
    XCTAssertEqualWithAccuracy(linePoints[0].y, end.y, 0.00001);
}

- (void)testTrimRangeOfSecondSubpathClosingEdge
{
    UIBezierPath *path = [self pathWithClosedSecondSubpath];
    XCTAssertEqual([path elementAtIndex:5].type, kCGPathElementCloseSubpath);

    // (100, 70) + t * (-80, -40) returns to the second move.
    [self assertTrimOfPath:path element:5 startsAt:CGPointMake(80, 60) endsAt:CGPointMake(50, 45)];
}

- (void)testTrimRangeOfLineAfterClose
{
    UIBezierPath *path = [self pathWithClosedSecondSubpath];
    [path addLineToPoint:CGPointMake(-20, 110)];

    // UIKit may insert a move between the close and the final line.
    __block NSInteger lineIndex = NSNotFound;
    [path iteratePathWithBlock:^(CGPathElement element, NSUInteger index) {
        if (index > 5 && element.type == kCGPathElementAddLineToPoint) {
            lineIndex = index;
        }
    }];
    XCTAssertNotEqual(lineIndex, NSNotFound);

    // (20, 30) + t * (-40, 80) starts at the closed subpath's move.
    [self assertTrimOfPath:path element:lineIndex startsAt:CGPointMake(10, 50) endsAt:CGPointMake(-5, 80)];
}

@end
