//
//  PerformanceBezierFlatTest.m
//  PerformanceBezierTests
//
//  Created by Adam Wulf on 11/18/20.
//  Copyright © 2020 Milestone Made. All rights reserved.
//

#import <XCTest/XCTest.h>
#import "PerformanceBezierAbstractTest.h"

@interface PerformanceBezierFlatTest : PerformanceBezierAbstractTest

@end

@implementation PerformanceBezierFlatTest

- (void)testSimpleFlatPath
{
    UIBezierPath *testPath = [UIBezierPath bezierPath];
    [testPath moveToPoint:CGPointMake(0, 0)];
    [testPath addCurveToPoint:CGPointMake(100, 0) controlPoint1:CGPointMake(50, -50) controlPoint2:CGPointMake(50, 50)];

    UIBezierPath *flatPath = [testPath bezierPathByFlatteningPath];

    XCTAssertEqualWithAccuracy([flatPath length], [testPath length], 0.5);
}

static UIBezierPath *CubicArchPath(void)
{
    UIBezierPath *path = [UIBezierPath bezierPath];
    [path moveToPoint:CGPointZero];
    [path addCurveToPoint:CGPointMake(100, 0) controlPoint1:CGPointMake(0, 100) controlPoint2:CGPointMake(100, 100)];
    return path;
}

- (void)testFlatteningCacheRespectsFlatnessThreshold
{
    UIBezierPath *expectedCoarse = [CubicArchPath() bezierPathByFlatteningPathWithFlatnessThreshold:5];
    UIBezierPath *expectedFine = [CubicArchPath() bezierPathByFlatteningPathWithFlatnessThreshold:0.1];

    // The cubic has speed 300 * (1 - 2t + 2t^2), giving an exact arc length of 200.
    XCTAssertTrue(expectedCoarse.isFlat);
    XCTAssertTrue(expectedFine.isFlat);
    XCTAssertEqualWithAccuracy(expectedCoarse.length, 200, 5);
    XCTAssertEqualWithAccuracy(expectedFine.length, 200, 0.1);
    XCTAssertLessThan(expectedCoarse.length, expectedFine.length);

    XCTExpectedFailureOptions *options = [XCTExpectedFailureOptions new];
    options.strict = YES;

    UIBezierPath *coarseFirst = CubicArchPath();
    XCTAssertTrue(CGPathEqualToPath([coarseFirst bezierPathByFlatteningPathWithFlatnessThreshold:5].CGPath, expectedCoarse.CGPath));
    UIBezierPath *fineAfterCoarse = [coarseFirst bezierPathByFlatteningPathWithFlatnessThreshold:0.1];
    XCTExpectFailureWithOptionsInBlock(@"The cache has a single stored flattened path, so threshold 0.1 reuses the threshold 5 result.", options, ^{
        XCTAssertTrue(CGPathEqualToPath(fineAfterCoarse.CGPath, expectedFine.CGPath), @"Fine request after coarse request");
    });

    UIBezierPath *fineFirst = CubicArchPath();
    XCTAssertTrue(CGPathEqualToPath([fineFirst bezierPathByFlatteningPathWithFlatnessThreshold:0.1].CGPath, expectedFine.CGPath));
    UIBezierPath *coarseAfterFine = [fineFirst bezierPathByFlatteningPathWithFlatnessThreshold:5];
    XCTExpectFailureWithOptionsInBlock(@"The cache has a single stored flattened path, so threshold 5 reuses the threshold 0.1 result.", options, ^{
        XCTAssertTrue(CGPathEqualToPath(coarseAfterFine.CGPath, expectedCoarse.CGPath), @"Coarse request after fine request");
    });
}

- (void)testFlatteningCacheRespectsDefaultFlatness
{
    UIBezierPath *expectedDefault = CubicArchPath().bezierPathByFlatteningPath;
    UIBezierPath *expectedCoarse = [CubicArchPath() bezierPathByFlatteningPathWithFlatnessThreshold:5];
    XCTAssertTrue(expectedDefault.isFlat);
    XCTAssertEqualWithAccuracy(expectedDefault.length, 200, 0.01);
    XCTAssertLessThan(expectedCoarse.length, expectedDefault.length);

    XCTExpectedFailureOptions *options = [XCTExpectedFailureOptions new];
    options.strict = YES;

    UIBezierPath *coarseFirst = CubicArchPath();
    XCTAssertTrue(CGPathEqualToPath([coarseFirst bezierPathByFlatteningPathWithFlatnessThreshold:5].CGPath, expectedCoarse.CGPath));
    UIBezierPath *defaultAfterCoarse = coarseFirst.bezierPathByFlatteningPath;
    XCTExpectFailureWithOptionsInBlock(@"The cache has a single stored flattened path, so the default flatness reuses the threshold 5 result.", options, ^{
        XCTAssertTrue(CGPathEqualToPath(defaultAfterCoarse.CGPath, expectedDefault.CGPath), @"Default request after coarse request");
    });

    UIBezierPath *defaultFirst = CubicArchPath();
    XCTAssertTrue(CGPathEqualToPath(defaultFirst.bezierPathByFlatteningPath.CGPath, expectedDefault.CGPath));
    UIBezierPath *coarseAfterDefault = [defaultFirst bezierPathByFlatteningPathWithFlatnessThreshold:5];
    XCTExpectFailureWithOptionsInBlock(@"The cache has a single stored flattened path, so threshold 5 reuses the default flatness result.", options, ^{
        XCTAssertTrue(CGPathEqualToPath(coarseAfterDefault.CGPath, expectedCoarse.CGPath), @"Coarse request after default request");
    });
}

- (void)testMutableFlattenedPathCopiesAreIsolated
{
    UIBezierPath *source = CubicArchPath();
    UIBezierPath *expectedSource = CubicArchPath();
    UIBezierPath *expectedFlat = [expectedSource bezierPathByFlatteningPathWithFlatnessThreshold:0.1];
    UIBezierPath *first = [source bezierPathByFlatteningPathWithFlatnessThreshold:0.1];
    UIBezierPath *second = [source bezierPathByFlatteningPathWithFlatnessThreshold:0.1 immutable:NO];

    [first addLineToPoint:CGPointMake(130, 40)];
    XCTAssertTrue(CGPointEqualToPoint(CGPathGetCurrentPoint(first.CGPath), CGPointMake(130, 40)));
    XCTAssertTrue(CGPathEqualToPath(second.CGPath, expectedFlat.CGPath));
    XCTAssertTrue(CGPathEqualToPath([source bezierPathByFlatteningPathWithFlatnessThreshold:0.1 immutable:YES].CGPath, expectedFlat.CGPath));

    [second removeAllPoints];
    XCTAssertTrue(CGPathIsEmpty(second.CGPath));
    XCTAssertTrue(CGPointEqualToPoint(CGPathGetCurrentPoint(first.CGPath), CGPointMake(130, 40)));
    XCTAssertTrue(CGPathEqualToPath(source.CGPath, expectedSource.CGPath));
    XCTAssertTrue(CGPathEqualToPath([source bezierPathByFlatteningPathWithFlatnessThreshold:0.1].CGPath, expectedFlat.CGPath));
}

- (void)testFlatteningCacheInvalidatedBySourceMutation
{
    for (NSNumber *requestedThreshold in @[@5, @0.1]) {
        CGFloat threshold = requestedThreshold.doubleValue;
        UIBezierPath *source = CubicArchPath();
        UIBezierPath *fresh = CubicArchPath();
        UIBezierPath *before = [source bezierPathByFlatteningPathWithFlatnessThreshold:threshold];
        UIBezierPath *expectedBefore = [CubicArchPath() bezierPathByFlatteningPathWithFlatnessThreshold:threshold];
        [source bezierPathByFlatteningPath];

        // Add a 30-40-50 line to the end of the cubic after warming both caches.
        [source addLineToPoint:CGPointMake(130, 40)];
        [fresh addLineToPoint:CGPointMake(130, 40)];
        UIBezierPath *after = [source bezierPathByFlatteningPathWithFlatnessThreshold:threshold];
        UIBezierPath *expectedAfter = [fresh bezierPathByFlatteningPathWithFlatnessThreshold:threshold];

        XCTAssertTrue(CGPathEqualToPath(before.CGPath, expectedBefore.CGPath));
        XCTAssertTrue(CGPathEqualToPath(after.CGPath, expectedAfter.CGPath), @"Threshold %@ after source mutation", requestedThreshold);
        XCTAssertTrue(CGPointEqualToPoint(CGPathGetCurrentPoint(after.CGPath), CGPointMake(130, 40)));
        XCTAssertEqualWithAccuracy(after.length, expectedBefore.length + 50, 0.001);
    }
}

- (void)testFlattenQuadratic {
    UIBezierPath *testPath = [UIBezierPath bezierPath];
    [testPath moveToPoint:CGPointMake(100, 100)];
    [testPath addQuadCurveToPoint:CGPointMake(200, 100) controlPoint:CGPointMake(150, 250)];

    UIBezierPath *flatPath = [testPath bezierPathByFlatteningPath];

    XCTAssertEqualWithAccuracy([flatPath length], [testPath length], 0.5);
}

- (void)testFlattenQuadratic2 {
    UIBezierPath *testPath = [UIBezierPath bezierPath];
    [testPath moveToPoint:CGPointMake(100, 100)];
    [testPath addQuadCurveToPoint:CGPointMake(200, 300) controlPoint:CGPointMake(150, 250)];

    UIBezierPath *flatPath = [testPath bezierPathByFlatteningPath];

    XCTAssertEqualWithAccuracy([flatPath length], [testPath length], 0.5);
}

- (void)testFlattenCubic {
    UIBezierPath *testPath = [UIBezierPath bezierPath];
    [testPath moveToPoint:CGPointMake(100, 100)];
    [testPath addCurveToPoint:CGPointMake(200, 200) controlPoint1:CGPointMake(150, 300) controlPoint2:CGPointMake(300, 150)];

    UIBezierPath *flatPath = [testPath bezierPathByFlatteningPath];

    XCTAssertEqualWithAccuracy([flatPath length], [testPath length], 0.5);
}

@end
