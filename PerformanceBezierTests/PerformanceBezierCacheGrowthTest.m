//
//  PerformanceBezierCacheGrowthTest.m
//  PerformanceBezierTests
//
//  Created by Adam Wulf on 5/1/26.
//  Copyright © 2026 Milestone Made. All rights reserved.
//

#import <XCTest/XCTest.h>
#import "PerformanceBezierAbstractTest.h"

@interface PerformanceBezierCacheGrowthTest : PerformanceBezierAbstractTest

@end

@implementation PerformanceBezierCacheGrowthTest

- (UIBezierPath *)pathWithLineSegmentCount:(NSInteger)count startingAt:(CGPoint)origin
{
    UIBezierPath *path = [UIBezierPath bezierPath];
    [path moveToPoint:origin];
    for (NSInteger i = 1; i <= count; i++) {
        [path addLineToPoint:CGPointMake(origin.x + i, origin.y)];
    }
    return path;
}

- (void)appendUnitLineSegments:(NSInteger)additionalCount toPath:(UIBezierPath *)path
{
    CGPoint last = [path lastPoint];
    for (NSInteger i = 1; i <= additionalCount; i++) {
        [path addLineToPoint:CGPointMake(last.x + i, last.y)];
    }
}

- (void)testElementLengthCacheGrowth
{
    UIBezierPath *path = [self pathWithLineSegmentCount:4 startingAt:CGPointMake(0, 0)];
    XCTAssertEqual([path elementCount], 5);

    XCTAssertEqualWithAccuracy([path lengthOfElement:1 withAcceptableError:0.5], 1.0, 0.0001);

    [self appendUnitLineSegments:195 toPath:path];
    XCTAssertEqual([path elementCount], 200);

    for (NSInteger idx = 1; idx < 200; idx++) {
        XCTAssertEqualWithAccuracy([path lengthOfElement:idx withAcceptableError:0.5], 1.0, 0.0001);
    }
}

- (void)testTotalLengthCacheGrowth
{
    UIBezierPath *path = [self pathWithLineSegmentCount:4 startingAt:CGPointMake(0, 0)];

    XCTAssertEqualWithAccuracy([path lengthOfPathThroughElement:2 withAcceptableError:0.5], 2.0, 0.0001);

    [self appendUnitLineSegments:95 toPath:path];

    XCTAssertEqualWithAccuracy([path lengthOfPathThroughElement:99 withAcceptableError:0.5], 99.0, 0.0001);
    XCTAssertEqualWithAccuracy([path lengthOfPathThroughElement:50 withAcceptableError:0.5], 50.0, 0.0001);
    XCTAssertEqualWithAccuracy([path lengthOfPathThroughElement:1 withAcceptableError:0.5], 1.0, 0.0001);
}

- (void)testChangesPositionCacheGrowth
{
    UIBezierPath *path = [self pathWithLineSegmentCount:4 startingAt:CGPointMake(0, 0)];

    XCTAssertTrue([path changesPositionDuringElement:1]);
    XCTAssertTrue([path changesPositionDuringElement:2]);

    [self appendUnitLineSegments:95 toPath:path];

    XCTAssertTrue([path changesPositionDuringElement:50]);
    XCTAssertTrue([path changesPositionDuringElement:99]);
}

- (void)testSubpathRangeCacheGrowsBeyondFloor
{
    UIBezierPath *path = [UIBezierPath bezierPath];
    for (NSInteger s = 0; s < 30; s++) {
        [path moveToPoint:CGPointMake(s * 100, 0)];
        [path addLineToPoint:CGPointMake(s * 100 + 50, 0)];
        [path addLineToPoint:CGPointMake(s * 100 + 50, 50)];
    }

    for (NSInteger s = 0; s < 30; s++) {
        NSRange rng = [path subpathRangeForElement:s * 3];
        XCTAssertEqual(rng.location, (NSUInteger)(s * 3));
        XCTAssertEqual(rng.length, (NSUInteger)3);
    }

    NSRange first = [path subpathRangeForElement:0];
    XCTAssertEqual(first.location, (NSUInteger)0);
    XCTAssertEqual(first.length, (NSUInteger)3);

    NSRange middle = [path subpathRangeForElement:45];
    XCTAssertEqual(middle.location, (NSUInteger)45);
    XCTAssertEqual(middle.length, (NSUInteger)3);
}

// Builds a 100-element path before the first cache write, then grows past it.
- (void)testCacheGrowthFromKnownElementCountSizing
{
    UIBezierPath *path = [self pathWithLineSegmentCount:99 startingAt:CGPointMake(0, 0)];
    XCTAssertEqual([path elementCount], 100);

    XCTAssertEqualWithAccuracy([path lengthOfElement:50 withAcceptableError:0.5], 1.0, 0.0001);

    [self appendUnitLineSegments:200 toPath:path];
    XCTAssertEqual([path elementCount], 300);

    XCTAssertEqualWithAccuracy([path lengthOfElement:250 withAcceptableError:0.5], 1.0, 0.0001);
    XCTAssertEqualWithAccuracy([path lengthOfElement:50 withAcceptableError:0.5], 1.0, 0.0001);
    XCTAssertEqualWithAccuracy([path lengthOfElement:299 withAcceptableError:0.5], 1.0, 0.0001);
}

// A decoded path computes element lengths correctly, at the start, middle and end.
- (void)testCacheSizingAfterArchiverRoundTrip
{
    UIBezierPath *path = [self pathWithLineSegmentCount:50 startingAt:CGPointMake(0, 0)];
    [path lengthOfElement:25 withAcceptableError:0.5];

    NSData *data = [NSKeyedArchiver archivedDataWithRootObject:path requiringSecureCoding:NO error:nil];
    UIBezierPath *restored = [NSKeyedUnarchiver unarchivedObjectOfClass:[UIBezierPath class] fromData:data error:nil];

    XCTAssertEqualWithAccuracy([restored lengthOfElement:25 withAcceptableError:0.5], 1.0, 0.0001);
    XCTAssertEqualWithAccuracy([restored lengthOfElement:0 withAcceptableError:0.5], 0.0, 0.0001);
    XCTAssertEqualWithAccuracy([restored lengthOfElement:50 withAcceptableError:0.5], 1.0, 0.0001);
}

- (void)testCachesResetAfterRemoveAllPoints
{
    UIBezierPath *path = [self pathWithLineSegmentCount:4 startingAt:CGPointMake(0, 0)];
    [path lengthOfElement:1 withAcceptableError:0.5];
    [path lengthOfPathThroughElement:2 withAcceptableError:0.5];
    [path changesPositionDuringElement:1];
    [path subpathRangeForElement:0];

    [path removeAllPoints];
    [path moveToPoint:CGPointMake(0, 0)];
    [path addLineToPoint:CGPointMake(10, 0)];

    XCTAssertEqualWithAccuracy([path lengthOfElement:1 withAcceptableError:0.5], 10.0, 0.0001);
    XCTAssertEqualWithAccuracy([path lengthOfPathThroughElement:1 withAcceptableError:0.5], 10.0, 0.0001);
    XCTAssertTrue([path changesPositionDuringElement:1]);
    NSRange rng = [path subpathRangeForElement:0];
    XCTAssertEqual(rng.location, (NSUInteger)0);
    XCTAssertEqual(rng.length, (NSUInteger)2);
}

// Mutating the copy must not corrupt the original's caches.
- (void)testCopiedPathHasIndependentCaches
{
    UIBezierPath *original = [self pathWithLineSegmentCount:4 startingAt:CGPointMake(0, 0)];
    [original lengthOfElement:1 withAcceptableError:0.5];

    UIBezierPath *copy = [original copy];

    [copy removeAllPoints];
    [copy moveToPoint:CGPointMake(0, 0)];
    for (NSInteger i = 1; i <= 100; i++) {
        [copy addLineToPoint:CGPointMake(i * 5, 0)];
    }
    [copy lengthOfElement:50 withAcceptableError:0.5];
    [copy lengthOfElement:99 withAcceptableError:0.5];

    XCTAssertEqual([original elementCount], 5);
    XCTAssertEqualWithAccuracy([original lengthOfElement:1 withAcceptableError:0.5], 1.0, 0.0001);
    XCTAssertEqualWithAccuracy([original lengthOfElement:4 withAcceptableError:0.5], 1.0, 0.0001);
}

- (void)testTransformAndContinueDrawingOnACopy
{
    UIBezierPath *original = [UIBezierPath bezierPath];
    [original moveToPoint:CGPointMake(1, 2)];
    [original addLineToPoint:CGPointMake(4, 2)];
    [original addLineToPoint:CGPointMake(4, 6)];
    XCTAssertEqualWithAccuracy(original.length, 7, 0.0001);
    XCTAssertTrue(CGRectEqualToRect(original.bounds, CGRectMake(1, 2, 3, 4)));
    XCTAssertFalse(original.isClosed);

    UIBezierPath *copy = [original copy];
    XCTAssertEqualWithAccuracy(copy.length, 7, 0.0001);
    [copy applyTransform:CGAffineTransformMake(2, 0, 0, 3, 10, -5)];
    // The two legs now have different scale factors. Neither the old total
    // nor a uniform scaling of it gives the correct length.
    XCTAssertTrue(CGPointEqualToPoint(copy.firstPoint, CGPointMake(12, 1)));
    XCTAssertTrue(CGPointEqualToPoint(copy.lastPoint, CGPointMake(18, 13)));
    XCTAssertTrue(CGRectEqualToRect(copy.bounds, CGRectMake(12, 1, 6, 12)));
    XCTAssertEqualWithAccuracy([copy lengthOfElement:1 withAcceptableError:0.5], 6, 0.0001);
    XCTAssertEqualWithAccuracy(copy.length, 18, 0.0001);
    XCTAssertTrue(NSEqualRanges([copy subpathRangeForElement:2], NSMakeRange(0, 3)));

    [copy addLineToPoint:CGPointMake(12, 13)];
    [copy closePath];
    XCTAssertEqualWithAccuracy(copy.length, 36, 0.0001);
    XCTAssertTrue(CGPointEqualToPoint(copy.lastPoint, CGPointMake(12, 1)));
    XCTAssertTrue(NSEqualRanges([copy subpathRangeForElement:2], NSMakeRange(0, 5)));
    XCTAssertTrue(copy.isClosed);
    XCTAssertFalse(original.isClosed);
    XCTAssertEqual(original.elementCount, 3);
    XCTAssertTrue(CGPointEqualToPoint([original elementAtIndex:2].points[0], CGPointMake(4, 6)));
    XCTAssertEqualWithAccuracy(original.length, 7, 0.0001);
}

static void recordStrokeElement(void *context, const CGPathElement *element)
{
    NSMutableArray *elements = (__bridge NSMutableArray *)context;
    [elements addObject:@(element->type)];
    if (element->type == kCGPathElementMoveToPoint || element->type == kCGPathElementAddLineToPoint) {
        [elements addObject:[NSValue valueWithCGPoint:element->points[0]]];
    }
}

- (void)testClosingAppendedStrokeAfterSourceReuse
{
    UIBezierPath *drawing = [self pathWithLineSegmentCount:2 startingAt:CGPointZero];
    XCTAssertEqualWithAccuracy(drawing.length, 2, 0.0001);
    XCTAssertTrue(NSEqualRanges([drawing subpathRangeForElement:2], NSMakeRange(0, 3)));
    XCTAssertFalse(drawing.isClosed);

    CGPoint strokeStart = CGPointMake(100, 100);
    CGPoint strokeEnd = CGPointMake(103, 104);
    UIBezierPath *stroke = [UIBezierPath bezierPath];
    [stroke moveToPoint:strokeStart];
    [stroke addLineToPoint:strokeEnd];
    XCTAssertEqualWithAccuracy(stroke.length, 5, 0.0001);
    XCTAssertTrue([stroke changesPositionDuringElement:1]);

    [drawing appendPath:stroke];
    [stroke removeAllPoints];
    [stroke moveToPoint:CGPointMake(-1, -1)];
    [stroke addLineToPoint:CGPointMake(-1, -1)];

    // The move adds no length. The 3-4-5 stroke adds five units each way.
    XCTAssertEqualWithAccuracy(drawing.length, 7, 0.0001);
    XCTAssertTrue(CGPointEqualToPoint(drawing.lastPoint, strokeEnd));
    XCTAssertTrue(NSEqualRanges([drawing subpathRangeForElement:4], NSMakeRange(3, 2)));

    [drawing closePath];
    CGPoint currentPoint = drawing.currentPoint;
    CGPoint lastPoint = drawing.lastPoint;

    // Compare the raw commands independently of UIKit's current point.
    NSMutableArray *elements = [NSMutableArray array];
    CGPathApply(drawing.CGPath, (__bridge void *)elements, recordStrokeElement);
    NSArray *expected = @[
        @(kCGPathElementMoveToPoint), [NSValue valueWithCGPoint:CGPointZero],
        @(kCGPathElementAddLineToPoint), [NSValue valueWithCGPoint:CGPointMake(1, 0)],
        @(kCGPathElementAddLineToPoint), [NSValue valueWithCGPoint:CGPointMake(2, 0)],
        @(kCGPathElementMoveToPoint), [NSValue valueWithCGPoint:strokeStart],
        @(kCGPathElementAddLineToPoint), [NSValue valueWithCGPoint:strokeEnd],
        @(kCGPathElementCloseSubpath)
    ];
    XCTAssertEqualObjects(elements, expected);
    XCTAssertEqualWithAccuracy(drawing.length, 12, 0.0001);

    BOOL returnsFirstMove = CGPointEqualToPoint(currentPoint, CGPointZero);
    XCTAssertTrue(returnsFirstMove || CGPointEqualToPoint(currentPoint, strokeStart), @"Unexpected UIKit currentPoint %@", NSStringFromCGPoint(currentPoint));
    XCTExpectedFailureOptions *options = [XCTExpectedFailureOptions new];
    options.enabled = returnsFirstMove;
    options.strict = YES;
    options.issueMatcher = ^BOOL(XCTIssue *issue) {
      return issue.type == XCTIssueTypeAssertionFailure && CGPointEqualToPoint(lastPoint, CGPointZero);
    };
    XCTExpectFailureWithOptionsInBlock(@"After append and close, lastPoint caches UIKit's currentPoint at the first move instead of the appended move.", options, ^{
      XCTAssertTrue(CGPointEqualToPoint(lastPoint, strokeStart), @"Expected lastPoint %@, got %@ (currentPoint %@, CGPath %@)",
                    NSStringFromCGPoint(strokeStart), NSStringFromCGPoint(lastPoint),
                    NSStringFromCGPoint(currentPoint), NSStringFromCGPoint(CGPathGetCurrentPoint(drawing.CGPath)));
    });

    XCTAssertTrue(drawing.isClosed);
    XCTAssertTrue([drawing changesPositionDuringElement:5]);
    XCTAssertTrue(NSEqualRanges([drawing subpathRangeForElement:4], NSMakeRange(3, 3)));
    XCTAssertTrue(NSEqualRanges([drawing subpathRangeForElement:2], NSMakeRange(0, 3)));
    XCTAssertFalse([stroke changesPositionDuringElement:1]);
    XCTAssertFalse(stroke.isClosed);
}

// Smoke test for crashes under high path churn; pair with ASan/leaks for full coverage.
- (void)testManySmallPathsAllocateAndFreeCleanly
{
    for (NSInteger i = 0; i < 5000; i++) {
        @autoreleasepool {
            UIBezierPath *path = [self pathWithLineSegmentCount:5 startingAt:CGPointMake(i, 0)];
            [path lengthOfElement:1 withAcceptableError:0.5];
            [path lengthOfPathThroughElement:4 withAcceptableError:0.5];
            [path subpathRangeForElement:0];
            [path changesPositionDuringElement:2];
        }
    }
}

@end
