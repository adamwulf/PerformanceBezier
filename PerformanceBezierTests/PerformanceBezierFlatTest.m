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

- (void)assertPolyline:(UIBezierPath *)path from:(CGPoint)start to:(CGPoint)end
{
    [path iteratePathWithBlock:^(CGPathElement element, NSUInteger index) {
        if (index == 0) {
            XCTAssertTrue(element.type == kCGPathElementMoveToPoint && CGPointEqualToPoint(element.points[0], start));
        } else {
            XCTAssertEqual(element.type, kCGPathElementAddLineToPoint, @"Unexpected element at index %lu", (unsigned long)index);
        }
    }];
    XCTAssertTrue(CGPointEqualToPoint(path.currentPoint, end));
}

- (CGFloat)checkedPeakOfFlattenedChain:(UIBezierPath *)flat firstQuadraticMidpoint:(CGPoint)midpoint
{
    [self assertPolyline:flat from:CGPointMake(-100, 0) to:CGPointMake(200, 100)];
    CGPathRef stroke = CGPathCreateCopyByStrokingPath(flat.CGPath, NULL, 2 * 0.1, kCGLineCapRound, kCGLineJoinRound, 0);
    XCTAssertTrue(CGPathContainsPoint(stroke, NULL, midpoint, NO), @"Missing first quadratic midpoint %@", NSStringFromCGPoint(midpoint));
    XCTAssertTrue(CGPathContainsPoint(stroke, NULL, CGPointMake(100, 100), NO), @"Missing join at (100, 100)");
    CGPathRelease(stroke);

    CGRect bounds = CGPathGetPathBoundingBox(flat.CGPath);
    XCTAssertEqualWithAccuracy(CGRectGetMinY(bounds), -75, 0.1, @"Trough of the leading cubic");
    return CGRectGetMaxY(bounds);
}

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

typedef struct {
    CGPoint sample;
    CGPoint previous;
    CGFloat distance;
} PolylineDistance;

static void MeasureDistanceToPolyline(void *info, const CGPathElement *element)
{
    PolylineDistance *measurement = info;
    if (element->type == kCGPathElementMoveToPoint) {
        measurement->previous = element->points[0];
    } else if (element->type == kCGPathElementAddLineToPoint) {
        CGPoint start = measurement->previous;
        CGPoint end = element->points[0];
        CGFloat dx = end.x - start.x;
        CGFloat dy = end.y - start.y;
        CGFloat squaredLength = dx * dx + dy * dy;
        CGFloat projection = squaredLength == 0 ? 0 : ((measurement->sample.x - start.x) * dx + (measurement->sample.y - start.y) * dy) / squaredLength;
        CGFloat t = MAX(0, MIN(1, projection));
        CGFloat distance = hypot(measurement->sample.x - (start.x + t * dx), measurement->sample.y - (start.y + t * dy));
        measurement->distance = MIN(measurement->distance, distance);
        measurement->previous = end;
    }
}

static CGFloat CubicArchDeviation(CGPathRef path)
{
    CGFloat maxDeviation = 0;
    for (NSInteger i = 0; i <= 100; i++) {
        CGFloat t = i / 100.0;
        // Evaluate the analytic cubic independently of the flattening implementation.
        CGPoint sample = CGPointMake(100 * t * t * (3 - 2 * t), 300 * t * (1 - t));
        PolylineDistance measurement = {sample, CGPointZero, CGFLOAT_MAX};
        CGPathApply(path, &measurement, MeasureDistanceToPolyline);
        maxDeviation = MAX(maxDeviation, measurement.distance);
    }
    return maxDeviation;
}

- (CGFloat)assertFlattenedArch:(UIBezierPath *)path end:(CGPoint)end length:(CGFloat)length tolerance:(CGFloat)tolerance
{
    XCTAssertTrue(path.isFlat);
    XCTAssertTrue(CGPointEqualToPoint(path.firstPoint, CGPointZero));
    XCTAssertTrue(CGPointEqualToPoint(CGPathGetCurrentPoint(path.CGPath), end));
    XCTAssertEqualWithAccuracy(path.length, length, MAX(0.05, 2 * tolerance));
    CGFloat deviation = CubicArchDeviation(path.CGPath);
    XCTAssertLessThanOrEqual(deviation, tolerance, @"Sampled cubic deviation exceeds flatness %g", tolerance);
    return deviation;
}

- (void)testFlatteningCacheRespectsFlatnessThreshold
{
    // The cubic has speed 300 * (1 - 2t + 2t^2), giving an exact arc length of 200.
    UIBezierPath *coarseFirst = CubicArchPath();
    [self assertFlattenedArch:[coarseFirst bezierPathByFlatteningPathWithFlatnessThreshold:5] end:CGPointMake(100, 0) length:200 tolerance:5];
    UIBezierPath *fineAfterCoarse = [coarseFirst bezierPathByFlatteningPathWithFlatnessThreshold:0.1];
    CGFloat fineDeviation = [self assertFlattenedArch:fineAfterCoarse end:CGPointMake(100, 0) length:200 tolerance:5];
    XCTAssertLessThanOrEqual(fineDeviation, 0.1, @"Fine request after coarse request exceeds flatness 0.1");

    UIBezierPath *fineFirst = CubicArchPath();
    [self assertFlattenedArch:[fineFirst bezierPathByFlatteningPathWithFlatnessThreshold:0.1] end:CGPointMake(100, 0) length:200 tolerance:0.1];
    UIBezierPath *coarseAfterFine = [fineFirst bezierPathByFlatteningPathWithFlatnessThreshold:5];
    [self assertFlattenedArch:coarseAfterFine end:CGPointMake(100, 0) length:200 tolerance:5];
}

- (void)testFlatteningCacheRespectsDefaultFlatness
{
    UIBezierPath *coarseFirst = CubicArchPath();
    [self assertFlattenedArch:[coarseFirst bezierPathByFlatteningPathWithFlatnessThreshold:5] end:CGPointMake(100, 0) length:200 tolerance:5];
    UIBezierPath *defaultAfterCoarse = coarseFirst.bezierPathByFlatteningPath;
    CGFloat defaultDeviation = [self assertFlattenedArch:defaultAfterCoarse end:CGPointMake(100, 0) length:200 tolerance:5];
    XCTAssertLessThanOrEqual(defaultDeviation, 0.01, @"Default request after coarse request exceeds flatness 0.01");

    UIBezierPath *defaultFirst = CubicArchPath();
    [self assertFlattenedArch:defaultFirst.bezierPathByFlatteningPath end:CGPointMake(100, 0) length:200 tolerance:0.01];
    UIBezierPath *coarseAfterDefault = [defaultFirst bezierPathByFlatteningPathWithFlatnessThreshold:5];
    [self assertFlattenedArch:coarseAfterDefault end:CGPointMake(100, 0) length:200 tolerance:5];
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
        UIBezierPath *before = [source bezierPathByFlatteningPathWithFlatnessThreshold:threshold];
        [source bezierPathByFlatteningPath];

        // Add a 30-40-50 line to the end of the cubic after warming both caches.
        [source addLineToPoint:CGPointMake(130, 40)];
        UIBezierPath *after = [source bezierPathByFlatteningPathWithFlatnessThreshold:threshold];
        [self assertFlattenedArch:before end:CGPointMake(100, 0) length:200 tolerance:threshold];
        [self assertFlattenedArch:after end:CGPointMake(130, 40) length:250 tolerance:threshold];
    }
}

- (void)testDefaultFlatteningCacheInvalidatedBySourceMutation
{
    UIBezierPath *source = CubicArchPath();
    UIBezierPath *before = source.bezierPathByFlatteningPath;
    [source bezierPathByFlatteningPathWithFlatnessThreshold:5];

    [source addLineToPoint:CGPointMake(130, 40)];
    UIBezierPath *after = source.bezierPathByFlatteningPath;
    [self assertFlattenedArch:before end:CGPointMake(100, 0) length:200 tolerance:0.01];
    [self assertFlattenedArch:after end:CGPointMake(130, 40) length:250 tolerance:0.01];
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

- (void)testFlattenCubicAfterQuadratic
{
    UIBezierPath *path = [UIBezierPath bezierPath];
    [path moveToPoint:CGPointMake(-100, 0)];
    [path addCurveToPoint:CGPointZero controlPoint1:CGPointMake(-100, -100) controlPoint2:CGPointMake(0, -100)];
    [path addQuadCurveToPoint:CGPointMake(100, 100) controlPoint:CGPointMake(100, 0)];
    [path addCurveToPoint:CGPointMake(200, 100) controlPoint1:CGPointMake(100, 200) controlPoint2:CGPointMake(200, 200)];

    UIBezierPath *flat = [path bezierPathByFlatteningPathWithFlatnessThreshold:0.1];

    // The final arch has y(t) = 100 + 300t(1 - t), peaking at t = 1/2.
    CGFloat peak = [self checkedPeakOfFlattenedChain:flat firstQuadraticMidpoint:CGPointMake(75, 25)];
    XCTAssertEqualWithAccuracy(peak, 175, 0.1, @"Peak of the cubic after a quadratic");
}

- (void)testFlattenConsecutiveQuadratics
{
    UIBezierPath *path = [UIBezierPath bezierPath];
    // As above, end the preceding cubic at zero so a reused third slot
    // and a zero-initialized one both differ from the quadratic endpoint.
    [path moveToPoint:CGPointMake(-100, 0)];
    [path addCurveToPoint:CGPointZero controlPoint1:CGPointMake(-100, -100) controlPoint2:CGPointMake(0, -100)];
    [path addQuadCurveToPoint:CGPointMake(100, 100) controlPoint:CGPointMake(50, -50)];
    [path addQuadCurveToPoint:CGPointMake(200, 100) controlPoint:CGPointMake(150, 250)];

    UIBezierPath *flat = [path bezierPathByFlatteningPathWithFlatnessThreshold:0.1];

    // The second quadratic peaks halfway between the baseline and its control point.
    CGFloat peak = [self checkedPeakOfFlattenedChain:flat firstQuadraticMidpoint:CGPointMake(50, 0)];
    XCTAssertEqualWithAccuracy(peak, 175, 0.1, @"Peak of the second quadratic");
}

- (void)testFlattenCubicNearItsStartingPoint
{
    UIBezierPath *path = [UIBezierPath bezierPath];
    [path moveToPoint:CGPointZero];
    [path addCurveToPoint:CGPointMake(100, 0) controlPoint1:CGPointMake(0, 75) controlPoint2:CGPointMake(-25, -100)];

    CGFloat tolerance = 0.1;
    UIBezierPath *flat = [path bezierPathByFlatteningPathWithFlatnessThreshold:tolerance];
    [self assertPolyline:flat from:CGPointZero to:CGPointMake(100, 0)];
    CGPathRef stroke = CGPathCreateCopyByStrokingPath(flat.CGPath, NULL, 2 * tolerance, kCGLineCapRound, kCGLineJoinRound, 0);
    XCTAssertTrue(CGPathContainsPoint(stroke, NULL, CGPointMake(3.125, -9.375), NO), @"Cubic midpoint at t = 1/2");

    // Evaluate the cubic where it swings back near the origin. The stroke
    // includes points within tolerance of any segment, even between vertices.
    CGFloat t = 7.0 / 16.0;
    CGFloat s = 1 - t;
    CGPoint point = CGPointMake(100 * t * t * t - 75 * s * t * t, 225 * s * s * t - 300 * s * t * t);
    XCTAssertTrue(CGPathContainsPoint(stroke, NULL, point, NO), @"Cubic point %@ at t = %g is more than %g from the flattened path", NSStringFromCGPoint(point), t, tolerance);
    CGPathRelease(stroke);
}

- (void)testFlattenCubicWithinToleranceAwayFromSubdivisionMidpoint
{
    UIBezierPath *path = [UIBezierPath bezierPath];
    [path moveToPoint:CGPointZero];
    [path addCurveToPoint:CGPointMake(100, 0) controlPoint1:CGPointMake(125, -50) controlPoint2:CGPointMake(25, -100)];

    CGFloat tolerance = 1;
    UIBezierPath *flat = [path bezierPathByFlatteningPathWithFlatnessThreshold:tolerance];
    [self assertPolyline:flat from:CGPointZero to:CGPointMake(100, 0)];

    // On [1/2, 3/4] the midpoint is within 1 of the chord, but the curve
    // extends past the start of that segment. Evaluate the cubic at t = 9/16.
    CGFloat t = 9.0 / 16.0;
    CGPoint point = CGPointMake(t * (375 - 675 * t + 400 * t * t), 150 * t * (t * t - 1));
    CGPathRef stroke = CGPathCreateCopyByStrokingPath(flat.CGPath, NULL, 2 * tolerance, kCGLineCapRound, kCGLineJoinRound, 0);
    XCTAssertTrue(CGPathContainsPoint(stroke, NULL, point, NO), @"Cubic point %@ at t = 9/16 is more than %g from the flattened path", NSStringFromCGPoint(point), tolerance);
    CGPathRelease(stroke);
}

- (void)testFlattenCubicWhenSubdivisionMidpointEqualsItsStart
{
    UIBezierPath *path = [UIBezierPath bezierPath];
    [path moveToPoint:CGPointMake(-18, -108)];
    [path addCurveToPoint:CGPointMake(6, 0) controlPoint1:CGPointMake(14, 48) controlPoint2:CGPointMake(-10, -12)];

    CGFloat tolerance = 0.1;
    UIBezierPath *flat = [path bezierPathByFlatteningPathWithFlatnessThreshold:tolerance];
    [self assertPolyline:flat from:CGPointMake(-18, -108) to:CGPointMake(6, 0)];

    // The right half starts at (0, 0) and returns there at its midpoint.
    // Between them, y(t) = 36(2t - 1)(4t - 3)(t - 1) gives y(5/8) = 1.6875.
    CGRect bounds = CGPathGetPathBoundingBox(flat.CGPath);
    XCTAssertGreaterThanOrEqual(CGRectGetMaxY(bounds), 1.6875 - tolerance, @"Missing the rise at t = 5/8");
}

- (void)testFlattenCubic {
    UIBezierPath *testPath = [UIBezierPath bezierPath];
    [testPath moveToPoint:CGPointMake(100, 100)];
    [testPath addCurveToPoint:CGPointMake(200, 200) controlPoint1:CGPointMake(150, 300) controlPoint2:CGPointMake(300, 150)];

    UIBezierPath *flatPath = [testPath bezierPathByFlatteningPath];

    XCTAssertEqualWithAccuracy([flatPath length], [testPath length], 0.5);
}

@end
