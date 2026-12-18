//
//  PerformanceBezierElementTest.m
//  PerformanceBezierTests
//
//  Created by Adam Wulf on 5/21/20.
//  Copyright © 2020 Milestone Made. All rights reserved.
//

#import "PerformanceBezierAbstractTest.h"

static const CGFloat DirectionTolerance = 0.0001;

static CGPoint EndDirection(UIBezierPath *path)
{
    CGFloat angle = path.tangentAtEnd;
    return CGPointMake(cos(angle), sin(angle));
}

static XCTExpectedFailureOptions *KnownDirectionFailure(CGPoint measured, CGFloat wrongX, CGFloat wrongY)
{
    XCTExpectedFailureOptions *options = [XCTExpectedFailureOptions new];
    options.strict = YES;
    options.issueMatcher = ^BOOL(XCTIssue *issue) {
        return issue.type == XCTIssueTypeAssertionFailure && hypot(measured.x - wrongX, measured.y - wrongY) <= DirectionTolerance;
    };
    return options;
}

#define XCTAssertDirection(direction, expectedX, expectedY) do { \
    CGPoint actual = (direction); \
    CGPoint expected = CGPointMake(expectedX, expectedY); \
    XCTAssertEqualWithAccuracy(hypot(actual.x - expected.x, actual.y - expected.y), 0, DirectionTolerance, @"Expected %@, got %@", NSStringFromCGPoint(expected), NSStringFromCGPoint(actual)); \
} while (0)

@interface PerformanceBezierElementTest : PerformanceBezierAbstractTest

@end

@implementation PerformanceBezierElementTest

- (void)testStartTangent {
    UIBezierPath* simplePath = [UIBezierPath bezierPath];
    [simplePath moveToPoint:CGPointMake(100, 100)];
    [simplePath addLineToPoint:CGPointMake(200, 100)];
    [simplePath addLineToPoint:CGPointMake(200, 99)];

    CGPoint tangent = [simplePath tangentOnPathAtElement:1 andTValue:0];
    
    XCTAssertEqual(tangent.x, 1);
    XCTAssertEqual(tangent.y, 0);

    tangent = [simplePath tangentOnPathAtElement:0 andTValue:0];

    XCTAssertEqual(tangent.x, 1);
    XCTAssertEqual(tangent.y, 0);

    tangent = [simplePath tangentOnPathAtElement:0 andTValue:1];

    XCTAssertEqual(tangent.x, 1);
    XCTAssertEqual(tangent.y, 0);

    tangent = [simplePath tangentOnPathAtElement:0 andTValue:.5];

    XCTAssertEqual(tangent.x, 1);
    XCTAssertEqual(tangent.y, 0);
}

- (void)testEndTangent {
    UIBezierPath* simplePath = [UIBezierPath bezierPath];
    [simplePath moveToPoint:CGPointMake(0, 0)];
    [simplePath addLineToPoint:CGPointMake(100, 0)];
    [simplePath addLineToPoint:CGPointMake(100, 100)];
    [simplePath addLineToPoint:CGPointMake(0, 100)];
    [simplePath closePath];

    CGPoint tangent = [simplePath tangentOnPathAtElement:4 andTValue:0];

    XCTAssertEqual(tangent.x, 0);
    XCTAssertEqual(tangent.y, -1);

    tangent = [simplePath tangentOnPathAtElement:4 andTValue:1];

    XCTAssertEqual(tangent.x, 0);
    XCTAssertEqual(tangent.y, -1);
}

- (void)testTangentsOnQuadraticAndCubicCurves
{
    UIBezierPath *path = [UIBezierPath bezierPath];
    [path moveToPoint:CGPointZero];
    [path addQuadCurveToPoint:CGPointMake(30, 120) controlPoint:CGPointMake(30, 0)];
    // The quadratic derivative is (60(1-t), 240t).
    XCTAssertDirection([path tangentOnPathAtElement:1 andTValue:0.25], 0.6, 0.8);
    XCTAssertDirection(EndDirection(path), 0, 1);

    [path addCurveToPoint:CGPointMake(110, 120) controlPoint1:CGPointMake(30, 200) controlPoint2:CGPointMake(110, 200)];
    // The cubic derivative is (480t(1-t), 240(1-2t)).
    XCTAssertDirection([path tangentOnPathAtElement:2 andTValue:0.75], 0.6, -0.8);
    XCTAssertDirection([path tangentOnPathAtElement:2 andTValue:1], 0, -1);
    XCTAssertDirection(EndDirection(path), 0, -1);
}

- (void)testTangentsFromCGPath
{
    CGMutablePathRef line = CGPathCreateMutable();
    CGPathMoveToPoint(line, NULL, 10, 20);
    CGPathAddLineToPoint(line, NULL, 10, 80);
    UIBezierPath *path = [UIBezierPath bezierPathWithCGPath:line];
    CGPathRelease(line);

    CGPoint endDirection = EndDirection(path);
    XCTExpectFailureWithOptionsInBlock(@"bezierPathWithCGPath: leaves tangentAtEnd at zero radians for a vertical line.", KnownDirectionFailure(endDirection, 1, 0), ^{
        XCTAssertDirection(endDirection, 0, 1);
    });
    XCTAssertDirection([path tangentOnPathAtElement:1 andTValue:1], 0, 1);
}

- (void)testReplacingCGPathUpdatesTangents
{
    UIBezierPath *path = [UIBezierPath bezierPath];
    [path moveToPoint:CGPointMake(70, 20)];
    [path addLineToPoint:CGPointMake(10, 20)];
    XCTAssertDirection(EndDirection(path), -1, 0);
    XCTAssertDirection([path tangentOnPathAtElement:1 andTValue:1], -1, 0);

    CGMutablePathRef line = CGPathCreateMutable();
    CGPathMoveToPoint(line, NULL, 10, 80);
    CGPathAddLineToPoint(line, NULL, 10, 20);
    path.CGPath = line;
    CGPathRelease(line);

    CGPoint endDirection = EndDirection(path);
    XCTExpectFailureWithOptionsInBlock(@"Replacing CGPath resets tangentAtEnd to zero without computing the direction of the new line.", KnownDirectionFailure(endDirection, 1, 0), ^{
        XCTAssertDirection(endDirection, 0, -1);
    });
    XCTAssertDirection([path tangentOnPathAtElement:1 andTValue:1], 0, -1);
}

- (void)testTranslationPreservesEndTangent
{
    UIBezierPath *path = [UIBezierPath bezierPath];
    [path moveToPoint:CGPointMake(10, 20)];
    [path addLineToPoint:CGPointMake(10, 80)];
    XCTAssertDirection(EndDirection(path), 0, 1);

    [path applyTransform:CGAffineTransformMakeTranslation(35, -15)];
    XCTAssertDirection(EndDirection(path), 0, 1);
}

- (void)testNonuniformScaleChangesCurveTangents
{
    UIBezierPath *path = [UIBezierPath bezierPath];
    [path moveToPoint:CGPointZero];
    [path addQuadCurveToPoint:CGPointMake(60, 40) controlPoint:CGPointMake(20, 0)];
    XCTAssertDirection([path tangentOnPathAtElement:1 andTValue:1], M_SQRT1_2, M_SQRT1_2);
    XCTAssertDirection(EndDirection(path), M_SQRT1_2, M_SQRT1_2);

    // Scaling takes the final control vector from (40, 40) to (60, 80).
    [path applyTransform:CGAffineTransformMakeScale(1.5, 2)];
    XCTAssertDirection([path tangentOnPathAtElement:1 andTValue:1], 0.6, 0.8);
    XCTAssertDirection(EndDirection(path), 0.6, 0.8);
}

- (void)testClockwiseArcWrapsToOffAxisEndTangent
{
    UIBezierPath *path = [UIBezierPath bezierPath];
    // Sweep clockwise past π to an end radius of (-40, -30), heading up and right.
    [path addArcWithCenter:CGPointMake(100, 100) radius:50 startAngle:M_PI_2 endAngle:atan2(-30, -40) clockwise:YES];
    XCTAssertDirection(EndDirection(path), 0.6, -0.8);
    XCTAssertDirection([path tangentOnPathAtElement:path.elementCount - 1 andTValue:1], 0.6, -0.8);
}

- (void)testCounterclockwiseArcOffAxisEndTangent
{
    UIBezierPath *path = [UIBezierPath bezierPath];
    // Sweep through zero to an end radius of (25, -60), heading up and left.
    [path addArcWithCenter:CGPointMake(100, 100) radius:65 startAngle:M_PI_2 endAngle:atan2(-60, 25) clockwise:NO];
    XCTAssertDirection(EndDirection(path), -12.0 / 13, -5.0 / 13);
    XCTAssertDirection([path tangentOnPathAtElement:path.elementCount - 1 andTValue:1], -12.0 / 13, -5.0 / 13);
}

- (void)testClockwiseArcUpdatesLineTangent
{
    UIBezierPath *path = [UIBezierPath bezierPath];
    [path moveToPoint:CGPointMake(150, 50)];
    [path addLineToPoint:CGPointMake(150, 100)];
    XCTAssertDirection(EndDirection(path), 0, 1);

    // Follow the circle from its rightmost point to the bottom, heading left.
    [path addArcWithCenter:CGPointMake(100, 100) radius:50 startAngle:0 endAngle:M_PI_2 clockwise:YES];
    XCTAssertDirection(EndDirection(path), -1, 0);
    XCTAssertDirection([path tangentOnPathAtElement:path.elementCount - 1 andTValue:1], -1, 0);
}

- (void)testClockwiseArcFactoryEndTangent
{
    // Halfway from the rightmost point to the bottom, the arc heads down and left.
    UIBezierPath *path = [UIBezierPath bezierPathWithArcCenter:CGPointMake(100, 100) radius:50 startAngle:0 endAngle:M_PI_4 clockwise:YES];
    XCTAssertDirection(EndDirection(path), -M_SQRT1_2, M_SQRT1_2);
    XCTAssertDirection([path tangentOnPathAtElement:path.elementCount - 1 andTValue:1], -M_SQRT1_2, M_SQRT1_2);
}

- (void)testCounterclockwiseArcEndTangent
{
    // Traversing from the bottom to the rightmost point ends heading up.
    UIBezierPath *path = [UIBezierPath bezierPathWithArcCenter:CGPointMake(100, 100) radius:50 startAngle:M_PI_2 endAngle:0 clockwise:NO];
    XCTAssertDirection(EndDirection(path), 0, -1);
    XCTAssertDirection([path tangentOnPathAtElement:path.elementCount - 1 andTValue:1], 0, -1);
}

- (void)testCounterclockwiseArcFactoryWrapsToOffAxisEndTangent
{
    // Take the long way around to the radius (30, 40), heading up and right.
    UIBezierPath *path = [UIBezierPath bezierPathWithArcCenter:CGPointMake(100, 100) radius:50 startAngle:0 endAngle:atan2(40, 30) clockwise:NO];
    XCTAssertDirection(EndDirection(path), 0.8, -0.6);
    XCTAssertDirection([path tangentOnPathAtElement:path.elementCount - 1 andTValue:1], 0.8, -0.6);
}

- (void)testFullCircleArcFactoryTangentThenLine
{
    // A full turn returns to (150, 100) heading down.
    UIBezierPath *path = [UIBezierPath bezierPathWithArcCenter:CGPointMake(100, 100) radius:50 startAngle:0 endAngle:2 * M_PI clockwise:YES];
    XCTAssertDirection(EndDirection(path), 0, 1);
    XCTAssertDirection([path tangentOnPathAtElement:path.elementCount - 1 andTValue:1], 0, 1);

    [path addLineToPoint:CGPointMake(120, 60)];
    XCTAssertDirection(EndDirection(path), -0.6, -0.8);
}

- (void)testEndTangentFollowsClosingEdge
{
    UIBezierPath *path = [UIBezierPath bezierPath];
    [path moveToPoint:CGPointMake(10, 10)];
    [path addLineToPoint:CGPointMake(40, 10)];
    [path addLineToPoint:CGPointMake(40, 50)];
    XCTAssertDirection(EndDirection(path), 0, 1);

    [path closePath];
    XCTAssertDirection(EndDirection(path), -0.6, -0.8);
}

- (void)testClosingTangentsUseTheCurrentSubpathStart
{
    UIBezierPath *path = [UIBezierPath bezierPath];
    [path moveToPoint:CGPointMake(0, 50)];
    [path addLineToPoint:CGPointMake(10, 50)];
    [path moveToPoint:CGPointMake(100, 10)];
    [path addLineToPoint:CGPointMake(130, 10)];
    [path addLineToPoint:CGPointMake(100, 50)];
    [path closePath];

    // The closing edge goes up to (100, 10). The first move is directly left.
    CGPoint closingDirection = [path tangentOnPathAtElement:5 andTValue:0.5];
    XCTAssertDirection(closingDirection, 0, -1);
    XCTAssertDirection(EndDirection(path), 0, -1);
}

- (void)testEndTangentAfterAddingLineToCGPath {
    CGMutablePathRef cgPath = CGPathCreateMutable();
    CGPathMoveToPoint(cgPath, NULL, 10, 20);
    CGPathAddLineToPoint(cgPath, NULL, 100, 100);
    UIBezierPath *path = [UIBezierPath bezierPathWithCGPath:cgPath];
    CGPathRelease(cgPath);

    [path addLineToPoint:CGPointMake(100, 200)];
    XCTAssertEqualWithAccuracy([path tangentAtEnd], M_PI_2, 0.0001);

    [path addLineToPoint:CGPointMake(200, 200)];
    XCTAssertEqualWithAccuracy([path tangentAtEnd], 0, 0.0001);
}

- (void)testEndTangent2 {
    UIBezierPath* simplePath = [UIBezierPath bezierPath];
    [simplePath moveToPoint:CGPointMake(0, 0)];
    [simplePath addLineToPoint:CGPointMake(100, 0)];
    [simplePath addLineToPoint:CGPointMake(100, 100)];
    [simplePath addLineToPoint:CGPointMake(0, 100)];
    [simplePath addLineToPoint:CGPointMake(0, 0)];
    [simplePath closePath];

    CGPoint tangent = [simplePath tangentOnPathAtElement:5 andTValue:0];

    XCTAssertEqual(tangent.x, 0);
    XCTAssertEqual(tangent.y, -1);

    tangent = [simplePath tangentOnPathAtElement:5 andTValue:1];

    XCTAssertEqual(tangent.x, 0);
    XCTAssertEqual(tangent.y, -1);

    tangent = [simplePath tangentOnPathAtElement:4 andTValue:1];

    XCTAssertEqual(tangent.x, 0);
    XCTAssertEqual(tangent.y, -1);
}

- (void)testCornerTangent {
    UIBezierPath* simplePath = [UIBezierPath bezierPath];
    [simplePath moveToPoint:CGPointMake(0, 0)];
    [simplePath addLineToPoint:CGPointMake(100, 0)];
    [simplePath addLineToPoint:CGPointMake(100, 100)];
    [simplePath addLineToPoint:CGPointMake(0, 100)];
    [simplePath addLineToPoint:CGPointMake(0, 0)];
    [simplePath closePath];

    CGPoint tangent = [simplePath tangentOnPathAtElement:1 andTValue:1];

    XCTAssertEqual(tangent.x, 1);
    XCTAssertEqual(tangent.y, 0);

    tangent = [simplePath tangentOnPathAtElement:2 andTValue:0];

    XCTAssertEqual(tangent.x, 0);
    XCTAssertEqual(tangent.y, 1);
}

- (void)testElementLength {
    UIBezierPath* simplePath = [UIBezierPath bezierPath];
    [simplePath moveToPoint:CGPointMake(100, 100)];
    [simplePath addLineToPoint:CGPointMake(200, 100)];
    [simplePath addLineToPoint:CGPointMake(200, 99)];

    CGFloat len = [simplePath lengthOfElement:1 withAcceptableError:kIntersectionPointPrecision];
    
    XCTAssertEqual(len, 100);
    
    NSData *archivedData1 = [NSKeyedArchiver archivedDataWithRootObject:simplePath requiringSecureCoding:NO error:nil];
    simplePath = [NSKeyedUnarchiver unarchivedObjectOfClass:[UIBezierPath class] fromData:archivedData1 error:nil];

    len = [simplePath lengthOfElement:1 withAcceptableError:kIntersectionPointPrecision];
    
    XCTAssertEqual(len, 100);
}

- (void)testLengthThroughElement {
    UIBezierPath* simplePath = [UIBezierPath bezierPath];
    [simplePath moveToPoint:CGPointMake(100, 100)];
    [simplePath addLineToPoint:CGPointMake(200, 100)];
    [simplePath addLineToPoint:CGPointMake(200, 99)];

    CGFloat len = [simplePath lengthOfPathThroughElement:0 withAcceptableError:kIntersectionPointPrecision];

    XCTAssertEqual(len, 0);

    len = [simplePath lengthOfPathThroughElement:1 withAcceptableError:kIntersectionPointPrecision];

    XCTAssertEqual(len, 100);

    len = [simplePath lengthOfPathThroughElement:2 withAcceptableError:kIntersectionPointPrecision];

    XCTAssertEqual(len, 101);

    NSData *archivedData2 = [NSKeyedArchiver archivedDataWithRootObject:simplePath requiringSecureCoding:NO error:nil];
    simplePath = [NSKeyedUnarchiver unarchivedObjectOfClass:[UIBezierPath class] fromData:archivedData2 error:nil];

    len = [simplePath lengthOfPathThroughElement:0 withAcceptableError:kIntersectionPointPrecision];

    XCTAssertEqual(len, 0);

    len = [simplePath lengthOfPathThroughElement:1 withAcceptableError:kIntersectionPointPrecision];

    XCTAssertEqual(len, 100);

    len = [simplePath lengthOfPathThroughElement:2 withAcceptableError:kIntersectionPointPrecision];

    XCTAssertEqual(len, 101);
}

/// Tests same as above, ensuring recursion will calculate correctly
- (void)testLengthThroughElement2 {
    UIBezierPath* simplePath = [UIBezierPath bezierPath];
    [simplePath moveToPoint:CGPointMake(100, 100)];
    [simplePath addLineToPoint:CGPointMake(200, 100)];
    [simplePath addLineToPoint:CGPointMake(200, 99)];

    CGFloat len = [simplePath lengthOfPathThroughElement:2 withAcceptableError:kIntersectionPointPrecision];

    XCTAssertEqual(len, 101);

    len = [simplePath lengthOfPathThroughElement:1 withAcceptableError:kIntersectionPointPrecision];

    XCTAssertEqual(len, 100);
}

- (void)testLengthThroughElement3 {
    UIBezierPath* simplePath = [UIBezierPath bezierPath];
    [simplePath moveToPoint:CGPointMake(100, 100)];
    [simplePath addLineToPoint:CGPointMake(200, 100)];
    [simplePath addLineToPoint:CGPointMake(200, 99)];

    CGFloat len = [simplePath lengthOfPathThroughElement:1 tValue:.75 withAcceptableError:kIntersectionPointPrecision];

    XCTAssertEqual(len, 75);

    len = [simplePath lengthOfPathThroughElement:2 tValue:.75 withAcceptableError:kIntersectionPointPrecision];

    XCTAssertEqual(len, 100.75);
}

- (void)testLengthThroughElement4 {
    UIBezierPath* simplePath = [UIBezierPath bezierPath];
    [simplePath moveToPoint:CGPointMake(100, 100)];
    [simplePath addLineToPoint:CGPointMake(200, 100)];
    [simplePath addLineToPoint:CGPointMake(199, 100)];
    [simplePath closePath];

    CGFloat len = [simplePath lengthOfPathThroughElement:1 tValue:.75 withAcceptableError:kIntersectionPointPrecision];

    XCTAssertEqual(len, 75);

    len = [simplePath lengthOfPathThroughElement:2 tValue:.75 withAcceptableError:kIntersectionPointPrecision];

    XCTAssertEqual(len, 100.75);

    len = [simplePath lengthOfPathThroughElement:3 tValue:0.5 withAcceptableError:kIntersectionPointPrecision];

    XCTAssertEqual(len, 150.5);

    len = [simplePath lengthOfPathThroughElement:2 tValue:0 withAcceptableError:kIntersectionPointPrecision];

    XCTAssertEqual(len, 100);

    len = [simplePath lengthOfPathThroughElement:2 tValue:1 withAcceptableError:kIntersectionPointPrecision];

    XCTAssertEqual(len, 101);
}

- (void)testCurvedLengthQueriesAtDifferentTolerances {
    UIBezierPath *path = [UIBezierPath bezierPath];
    [path moveToPoint:CGPointZero];
    [path addCurveToPoint:CGPointMake(100, 0) controlPoint1:CGPointMake(0, 100) controlPoint2:CGPointMake(100, 100)];

    // Integrating the speed 300 * (1 - 2t + 2t^2) gives
    // an exact arc length of 300t - 300t^2 + 200t^3.
    CGFloat coarse = 25;
    CGFloat fine = 0.001;
    XCTAssertEqualWithAccuracy([path lengthOfElement:1 withAcceptableError:coarse], 200, coarse);
    XCTAssertEqualWithAccuracy([path lengthOfPathThroughElement:1 tValue:0.25 withAcceptableError:fine], 59.375, fine);
    XCTAssertEqualWithAccuracy([path lengthOfPathThroughElement:1 withAcceptableError:fine], 200, fine);
    XCTAssertEqualWithAccuracy([path lengthOfElement:1 withAcceptableError:fine], 200, fine);
    XCTAssertEqualWithAccuracy([path lengthOfPathThroughElement:1 tValue:0.75 withAcceptableError:fine], 140.625, fine);
    XCTAssertEqualWithAccuracy([path lengthOfPathThroughElement:1 tValue:1 withAcceptableError:fine], 200, fine);

    // Switch tolerance through the cumulative API, then request a finer element length again.
    XCTAssertEqualWithAccuracy([path lengthOfPathThroughElement:1 withAcceptableError:coarse], 200, coarse);
    XCTAssertEqualWithAccuracy([path lengthOfPathThroughElement:1 tValue:0.25 withAcceptableError:coarse], 59.375, coarse);
    XCTAssertEqualWithAccuracy([path lengthOfElement:1 withAcceptableError:fine], 200, fine);
    XCTAssertEqualWithAccuracy([path lengthOfPathThroughElement:1 tValue:0.25 withAcceptableError:fine], 59.375, fine);
    XCTAssertEqualWithAccuracy([path lengthOfPathThroughElement:1 withAcceptableError:fine], 200, fine);
}

- (void)testCurvedLengthThroughMultipleSubpaths {
    UIBezierPath *path = [UIBezierPath bezierPath];
    [path moveToPoint:CGPointZero];
    [path addCurveToPoint:CGPointMake(100, 0) controlPoint1:CGPointMake(0, 100) controlPoint2:CGPointMake(100, 100)];
    [path moveToPoint:CGPointMake(300, 400)];
    [path addQuadCurveToPoint:CGPointMake(400, 500) controlPoint:CGPointMake(400, 400)];
    [path closePath];

    // The first curve has length 200. Integrating the second curve's speed,
    // 200 * sqrt((1 - t)^2 + t^2), gives this symmetric quadratic's length.
    CGFloat quadraticLength = 100 + 100 / sqrt(2) * asinh(1);
    CGFloat closingLength = hypot(100, 100);
    CGFloat totalLength = 200 + quadraticLength + closingLength;
    CGFloat coarse = 25;
    CGFloat fine = 0.001;

    XCTAssertEqualWithAccuracy([path lengthOfPathThroughElement:4 withAcceptableError:coarse], totalLength, 2 * coarse);
    // Request a partial later element before its full length at the finer tolerance.
    XCTAssertEqualWithAccuracy([path lengthOfPathThroughElement:3 tValue:0.5 withAcceptableError:fine], 200 + quadraticLength / 2, 2 * fine);
    XCTAssertEqualWithAccuracy([path lengthOfPathThroughElement:4 withAcceptableError:fine], totalLength, 2 * fine);
    XCTAssertEqualWithAccuracy([path lengthOfElement:3 withAcceptableError:fine], quadraticLength, fine);
    XCTAssertEqualWithAccuracy([path lengthOfElement:4 withAcceptableError:fine], closingLength, fine);

    // A move contributes no length and the close returns to the second subpath's start.
    XCTAssertEqualWithAccuracy([path lengthOfElement:2 withAcceptableError:fine], 0, fine);
    XCTAssertEqualWithAccuracy([path lengthOfPathThroughElement:2 withAcceptableError:fine], 200, fine);
    XCTAssertEqualWithAccuracy([path lengthOfPathThroughElement:3 tValue:0 withAcceptableError:fine], 200, fine);
    XCTAssertEqualWithAccuracy([path lengthOfPathThroughElement:4 tValue:0.25 withAcceptableError:fine], 200 + quadraticLength + closingLength / 4, 2 * fine);
    XCTAssertEqualWithAccuracy([path lengthOfPathThroughElement:3 withAcceptableError:fine], 200 + quadraticLength, 2 * fine);
    XCTAssertEqualWithAccuracy([path lengthOfPathThroughElement:4 withAcceptableError:fine], totalLength, 2 * fine);
    XCTAssertEqualWithAccuracy([path length], totalLength, 1);
}

/// Tests same as above, ensuring recursion will calculate correctly
- (void)testMultipleSubpaths {
    UIBezierPath *path;
    path = [UIBezierPath bezierPathWithRect:CGRectMake(100, 100, 600, 400)];
    [path appendPath:[[UIBezierPath bezierPathWithRect:CGRectMake(150, 150, 200, 200)] bezierPathByReversingPath]];

    CGFloat len = [path lengthOfPathThroughElement:2 withAcceptableError:kIntersectionPointPrecision];

    XCTAssertEqual(len, 1000);

    len = [path lengthOfPathThroughElement:1 withAcceptableError:kIntersectionPointPrecision];

    XCTAssertEqual(len, 600);

    len = [path length];

    XCTAssertEqual(len, 2800);

    // read from cache
    len = [path length];

    XCTAssertEqual(len, 2800);
}

/// Tests same as above, ensuring recursion will calculate correctly
- (void)testEmptyPathLength {
    UIBezierPath *path = [UIBezierPath bezierPath];

    CGFloat len = [path length];

    XCTAssertEqual(len, 0);
}

- (void)testSubpathRangeForIndexClosePath
{
    NSRange key = NSMakeRange(0, 4);
    UIBezierPath *path = [UIBezierPath bezierPath];
    [path moveToPoint:CGPointMake(0, 0)];
    [path addLineToPoint:CGPointMake(0, 100)];
    [path addLineToPoint:CGPointMake(100, 0)];
    [path closePath];

    NSRange rng = [path subpathRangeForElement:0];

    XCTAssertEqual(rng.location, key.location);
    XCTAssertEqual(rng.length, key.length);

    rng = [path subpathRangeForElement:1];

    XCTAssertEqual(rng.location, key.location);
    XCTAssertEqual(rng.length, key.length);

    rng = [path subpathRangeForElement:2];

    XCTAssertEqual(rng.location, key.location);
    XCTAssertEqual(rng.length, key.length);

    rng = [path subpathRangeForElement:3];

    XCTAssertEqual(rng.location, key.location);
    XCTAssertEqual(rng.length, key.length);
}

- (void)testSubpathRangeForIndexOpenPath
{
    NSRange key = NSMakeRange(0, 3);
    UIBezierPath *path = [UIBezierPath bezierPath];
    [path moveToPoint:CGPointMake(0, 0)];
    [path addLineToPoint:CGPointMake(0, 100)];
    [path addLineToPoint:CGPointMake(100, 0)];

    NSRange rng = [path subpathRangeForElement:0];

    XCTAssertEqual(rng.location, key.location);
    XCTAssertEqual(rng.length, key.length);

    rng = [path subpathRangeForElement:1];

    XCTAssertEqual(rng.location, key.location);
    XCTAssertEqual(rng.length, key.length);

    rng = [path subpathRangeForElement:2];

    XCTAssertEqual(rng.location, key.location);
    XCTAssertEqual(rng.length, key.length);

    // Test that the cache works
    key = NSMakeRange(0, 4);
    [path addLineToPoint:CGPointMake(200, 0)];

    rng = [path subpathRangeForElement:0];

    XCTAssertEqual(rng.location, key.location);
    XCTAssertEqual(rng.length, key.length);

    rng = [path subpathRangeForElement:1];

    XCTAssertEqual(rng.location, key.location);
    XCTAssertEqual(rng.length, key.length);

    rng = [path subpathRangeForElement:2];

    XCTAssertEqual(rng.location, key.location);
    XCTAssertEqual(rng.length, key.length);
}

- (void)testSubpathRangeForIndexMultiplePaths
{
    NSRange key1 = NSMakeRange(0, 3);
    NSRange key2 = NSMakeRange(3, 3);
    UIBezierPath *path = [UIBezierPath bezierPath];
    [path moveToPoint:CGPointMake(0, 0)];
    [path addLineToPoint:CGPointMake(0, 100)];
    [path addLineToPoint:CGPointMake(100, 0)];
    [path moveToPoint:CGPointMake(0, 0)];
    [path addLineToPoint:CGPointMake(0, 100)];
    [path addLineToPoint:CGPointMake(100, 0)];

    NSRange rng = [path subpathRangeForElement:0];

    XCTAssertEqual(rng.location, key1.location);
    XCTAssertEqual(rng.length, key1.length);

    rng = [path subpathRangeForElement:1];

    XCTAssertEqual(rng.location, key1.location);
    XCTAssertEqual(rng.length, key1.length);

    rng = [path subpathRangeForElement:2];

    XCTAssertEqual(rng.location, key1.location);
    XCTAssertEqual(rng.length, key1.length);

    rng = [path subpathRangeForElement:3];

    XCTAssertEqual(rng.location, key2.location);
    XCTAssertEqual(rng.length, key2.length);

    rng = [path subpathRangeForElement:4];

    XCTAssertEqual(rng.location, key2.location);
    XCTAssertEqual(rng.length, key2.length);

    rng = [path subpathRangeForElement:5];

    XCTAssertEqual(rng.location, key2.location);
    XCTAssertEqual(rng.length, key2.length);
}

- (void)testSubpathRangeForIndexAdjacentMoveTo
{
    UIBezierPath *path = [UIBezierPath bezierPath];
    [path moveToPoint:CGPointMake(0, 0)];
    [path moveToPoint:CGPointMake(0, 0)];
    [path moveToPoint:CGPointMake(0, 0)];

    NSRange rng = [path subpathRangeForElement:0];

    XCTAssertEqual([path elementCount], 1);
    XCTAssertEqual(rng.location, 0);
    XCTAssertEqual(rng.length, 1);
}

- (void)testSubpathRangeForIndexTinyPaths
{
    UIBezierPath *path = [UIBezierPath bezierPath];
    [path moveToPoint:CGPointMake(0, 0)];
    [path closePath];
    [path moveToPoint:CGPointMake(0, 0)];
    [path closePath];
    [path moveToPoint:CGPointMake(0, 0)];
    [path closePath];

    NSRange rng = [path subpathRangeForElement:0];

    XCTAssertEqual(rng.location, 0);
    XCTAssertEqual(rng.length, 2);

    rng = [path subpathRangeForElement:1];

    XCTAssertEqual(rng.location, 0);
    XCTAssertEqual(rng.length, 2);

    rng = [path subpathRangeForElement:2];

    XCTAssertEqual(rng.location, 2);
    XCTAssertEqual(rng.length, 2);

    rng = [path subpathRangeForElement:3];

    XCTAssertEqual(rng.location, 2);
    XCTAssertEqual(rng.length, 2);

    rng = [path subpathRangeForElement:4];

    XCTAssertEqual(rng.location, 4);
    XCTAssertEqual(rng.length, 2);

    rng = [path subpathRangeForElement:5];

    XCTAssertEqual(rng.location, 4);
    XCTAssertEqual(rng.length, 2);
}

- (void)testChangesPositionAfterClosingSecondSubpath
{
    CGPoint secondStart = CGPointMake(20, 30);
    UIBezierPath *line = [UIBezierPath bezierPath];
    [line moveToPoint:CGPointMake(-50, 10)];
    [line addLineToPoint:CGPointMake(-30, 20)];
    [line moveToPoint:secondStart];
    [line addLineToPoint:CGPointMake(60, -10)];
    [line addLineToPoint:CGPointMake(100, 70)];
    [line closePath];

    UIBezierPath *quad = [line copy];
    [line addLineToPoint:secondStart];
    [quad addQuadCurveToPoint:secondStart controlPoint:CGPointMake(20, 60)];

    // Inspect the CGPath directly without replacing either path's mutation caches.
    NSInteger (^terminalIndex)(UIBezierPath *, CGPathElementType) = ^NSInteger(UIBezierPath *path, CGPathElementType type) {
      NSMutableArray<NSNumber *> *types = [NSMutableArray array];
      [path iteratePathWithBlock:^(CGPathElement element, NSUInteger idx) {
        [types addObject:@(element.type)];
      }];

      XCTAssertEqual(path.elementCount, (NSInteger)types.count);
      NSInteger last = (NSInteger)types.count - 1;
      XCTAssertEqualObjects(types.lastObject, @(type));
      NSInteger close = last - 1;
      if ([types[close] integerValue] == kCGPathElementMoveToPoint) {
          close--; // UIKit may insert a move immediately after the close.
      }
      XCTAssertEqualObjects(types[close], @(kCGPathElementCloseSubpath));
      return last;
    };
    NSInteger lineIndex = terminalIndex(line, kCGPathElementAddLineToPoint);
    NSInteger quadIndex = terminalIndex(quad, kCGPathElementAddQuadCurveToPoint);

    // Both end at the closed subpath's start, but the curve moves toward its control point.
    XCTAssertFalse([line changesPositionDuringElement:lineIndex]);
    XCTAssertTrue([quad changesPositionDuringElement:quadIndex]);
}

- (void)testSubpathChangesDuring
{
    UIBezierPath *path = [UIBezierPath bezierPath];
    [path moveToPoint:CGPointMake(0, 0)];
    [path closePath];
    [path moveToPoint:CGPointMake(0, 0)];
    [path closePath];
    [path moveToPoint:CGPointMake(0, 0)];
    [path closePath];

    XCTAssertFalse([path changesPositionDuringElement:0]);
    XCTAssertFalse([path changesPositionDuringElement:1]);
    XCTAssertFalse([path changesPositionDuringElement:2]);
    XCTAssertFalse([path changesPositionDuringElement:3]);
    XCTAssertFalse([path changesPositionDuringElement:4]);
    XCTAssertFalse([path changesPositionDuringElement:5]);
}

- (void)testSubpathChangesDuring2
{
    UIBezierPath *path = [UIBezierPath bezierPath];
    [path moveToPoint:CGPointMake(0, 0)];
    [path addLineToPoint:CGPointMake(100, 0)];
    [path closePath];
    [path moveToPoint:CGPointMake(100, 0)];
    [path closePath];
    [path moveToPoint:CGPointMake(0, 0)];
    [path closePath];

    XCTAssertFalse([path changesPositionDuringElement:0]);
    XCTAssertTrue([path changesPositionDuringElement:1]);
    XCTAssertTrue([path changesPositionDuringElement:2]);
    XCTAssertFalse([path changesPositionDuringElement:3]);
    XCTAssertFalse([path changesPositionDuringElement:4]);
    XCTAssertFalse([path changesPositionDuringElement:5]);

    // verify cache works
    XCTAssertFalse([path changesPositionDuringElement:0]);
    XCTAssertTrue([path changesPositionDuringElement:1]);
    XCTAssertTrue([path changesPositionDuringElement:2]);
    XCTAssertFalse([path changesPositionDuringElement:3]);
    XCTAssertFalse([path changesPositionDuringElement:4]);
    XCTAssertFalse([path changesPositionDuringElement:5]);
}

- (void)testSubpathChangesDuring3
{
    UIBezierPath *path = [UIBezierPath bezierPath];
    [path moveToPoint:CGPointMake(0, 0)];
    [path addLineToPoint:CGPointMake(100, 0)];
    [path addLineToPoint:CGPointMake(0, 0)];
    [path closePath];

    XCTAssertFalse([path changesPositionDuringElement:0]);
    XCTAssertTrue([path changesPositionDuringElement:1]);
    XCTAssertTrue([path changesPositionDuringElement:2]);
    XCTAssertFalse([path changesPositionDuringElement:3]);
}

- (void)testSubpathChangesDuring4
{
    UIBezierPath *path = [UIBezierPath bezierPath];
    [path moveToPoint:CGPointMake(0, 0)];
    [path addLineToPoint:CGPointMake(100, 0)];
    [path addLineToPoint:CGPointMake(100, 0)];
    [path addLineToPoint:CGPointMake(100, 0)];
    [path addLineToPoint:CGPointMake(100, 0)];
    [path addLineToPoint:CGPointMake(100, 0)];
    [path addLineToPoint:CGPointMake(0, 0)];
    [path closePath];

    XCTAssertFalse([path changesPositionDuringElement:0]);
    XCTAssertTrue([path changesPositionDuringElement:1]);
    XCTAssertFalse([path changesPositionDuringElement:2]);
    XCTAssertFalse([path changesPositionDuringElement:3]);
    XCTAssertFalse([path changesPositionDuringElement:4]);
    XCTAssertFalse([path changesPositionDuringElement:5]);
    XCTAssertTrue([path changesPositionDuringElement:6]);
    XCTAssertFalse([path changesPositionDuringElement:7]);
}

- (void)testSubpathChangesDuring5
{
    UIBezierPath *path = [UIBezierPath bezierPath];
    [path moveToPoint:CGPointMake(0, 0)];
    [path addLineToPoint:CGPointMake(100, 0)];
    [path addLineToPoint:CGPointMake(100, 0)];
    [path addLineToPoint:CGPointMake(100, 0)];
    [path addLineToPoint:CGPointMake(100, 0)];
    [path addLineToPoint:CGPointMake(100, 0)];
    [path closePath];

    XCTAssertFalse([path changesPositionDuringElement:0]);
    XCTAssertTrue([path changesPositionDuringElement:1]);
    XCTAssertFalse([path changesPositionDuringElement:2]);
    XCTAssertFalse([path changesPositionDuringElement:3]);
    XCTAssertFalse([path changesPositionDuringElement:4]);
    XCTAssertFalse([path changesPositionDuringElement:5]);
    XCTAssertTrue([path changesPositionDuringElement:6]);
}

- (void)testSubpathChangesDuring6
{
    UIBezierPath *path = [UIBezierPath bezierPath];
    [path moveToPoint:CGPointMake(0, 0)];
    [path addLineToPoint:CGPointMake(100, 0)];
    [path addQuadCurveToPoint:CGPointMake(100, 0) controlPoint:CGPointMake(100, 0)];
    [path addQuadCurveToPoint:CGPointMake(200, 0) controlPoint:CGPointMake(100, 0)];
    [path addQuadCurveToPoint:CGPointMake(100, 0) controlPoint:CGPointMake(100, 0)];
    [path addQuadCurveToPoint:CGPointMake(100, 0) controlPoint:CGPointMake(200, 0)];
    [path addQuadCurveToPoint:CGPointMake(100, 0) controlPoint:CGPointMake(100, 0)];
    [path closePath];

    XCTAssertFalse([path changesPositionDuringElement:0]);
    XCTAssertTrue([path changesPositionDuringElement:1]);
    XCTAssertFalse([path changesPositionDuringElement:2]);
    XCTAssertTrue([path changesPositionDuringElement:3]);
    XCTAssertTrue([path changesPositionDuringElement:4]);
    XCTAssertTrue([path changesPositionDuringElement:5]);
    XCTAssertFalse([path changesPositionDuringElement:6]);
    XCTAssertTrue([path changesPositionDuringElement:7]);
}

- (void)testSubpathChangesDuring7
{
    UIBezierPath *path = [UIBezierPath bezierPath];
    [path moveToPoint:CGPointMake(0, 0)];
    [path addLineToPoint:CGPointMake(100, 0)];
    [path addCurveToPoint:CGPointMake(100, 0) controlPoint1:CGPointMake(100, 0) controlPoint2:CGPointMake(100, 0)];
    [path addCurveToPoint:CGPointMake(200, 0) controlPoint1:CGPointMake(100, 0) controlPoint2:CGPointMake(100, 0)];
    [path addCurveToPoint:CGPointMake(100, 0) controlPoint1:CGPointMake(100, 0) controlPoint2:CGPointMake(100, 0)];
    [path addCurveToPoint:CGPointMake(100, 0) controlPoint1:CGPointMake(200, 0) controlPoint2:CGPointMake(100, 0)];
    [path addCurveToPoint:CGPointMake(100, 0) controlPoint1:CGPointMake(100, 0) controlPoint2:CGPointMake(100, 0)];
    [path addCurveToPoint:CGPointMake(100, 0) controlPoint1:CGPointMake(100, 0) controlPoint2:CGPointMake(200, 0)];
    [path closePath];

    XCTAssertFalse([path changesPositionDuringElement:0]);
    XCTAssertTrue([path changesPositionDuringElement:1]);
    XCTAssertFalse([path changesPositionDuringElement:2]);
    XCTAssertTrue([path changesPositionDuringElement:3]);
    XCTAssertTrue([path changesPositionDuringElement:4]);
    XCTAssertTrue([path changesPositionDuringElement:5]);
    XCTAssertFalse([path changesPositionDuringElement:6]);
    XCTAssertTrue([path changesPositionDuringElement:7]);
    XCTAssertTrue([path changesPositionDuringElement:8]);
}

- (void)testTValueLoopBackwardClose
{
    UIBezierPath *path = [UIBezierPath bezierPath];
    [path moveToPoint:CGPointMake(400, 300)];
    [path addLineToPoint:CGPointMake(300, 400)];
    [path addLineToPoint:CGPointMake(200, 300)];
    [path addLineToPoint:CGPointMake(300, 200)];
    [path addLineToPoint:CGPointMake(400, 300)];
    [path closePath];

    XCTAssertFalse([path changesPositionDuringElement:0]);
    XCTAssertTrue([path changesPositionDuringElement:1]);
    XCTAssertTrue([path changesPositionDuringElement:2]);
    XCTAssertTrue([path changesPositionDuringElement:3]);
    XCTAssertTrue([path changesPositionDuringElement:4]);
    XCTAssertFalse([path changesPositionDuringElement:5]);
}

- (void)testTValueClippingCase
{
    UIBezierPath *path = [UIBezierPath bezierPath];
    [path moveToPoint:CGPointMake(400, 300)];
    [path addCurveToPoint:CGPointMake(300, 400) controlPoint1:CGPointMake(400, 355.22847498) controlPoint2:CGPointMake(355.22847498, 400)];
    [path addCurveToPoint:CGPointMake(200, 300) controlPoint1:CGPointMake(244.77152502, 400) controlPoint2:CGPointMake(200, 355.22847498)];
    [path addCurveToPoint:CGPointMake(300, 200) controlPoint1:CGPointMake(200, 244.77152502) controlPoint2:CGPointMake(244.77152502, 200)];
    [path addCurveToPoint:CGPointMake(400, 300) controlPoint1:CGPointMake(355.22847498, 200) controlPoint2:CGPointMake(400, 244.77152502)];
    [path closePath];

    XCTAssertFalse([path changesPositionDuringElement:0]);
    XCTAssertTrue([path changesPositionDuringElement:1]);
    XCTAssertTrue([path changesPositionDuringElement:2]);
    XCTAssertTrue([path changesPositionDuringElement:3]);
    XCTAssertTrue([path changesPositionDuringElement:4]);
    XCTAssertFalse([path changesPositionDuringElement:5]);
}

- (void)testTValueLoopBackwardClose2
{
    UIBezierPath *path = [UIBezierPath bezierPath];
    [path moveToPoint:CGPointMake(400, 300)];
    [path addLineToPoint:CGPointMake(300, 400)];
    [path addLineToPoint:CGPointMake(200, 300)];
    [path addLineToPoint:CGPointMake(300, 200)];
    [path closePath];

    XCTAssertFalse([path changesPositionDuringElement:0]);
    XCTAssertTrue([path changesPositionDuringElement:1]);
    XCTAssertTrue([path changesPositionDuringElement:2]);
    XCTAssertTrue([path changesPositionDuringElement:3]);
    XCTAssertTrue([path changesPositionDuringElement:4]);
}

- (void)testTValueClippingCase2
{
    UIBezierPath *path = [UIBezierPath bezierPath];
    [path moveToPoint:CGPointMake(400, 300)];
    [path addCurveToPoint:CGPointMake(300, 400) controlPoint1:CGPointMake(400, 355.22847498) controlPoint2:CGPointMake(355.22847498, 400)];
    [path addCurveToPoint:CGPointMake(200, 300) controlPoint1:CGPointMake(244.77152502, 400) controlPoint2:CGPointMake(200, 355.22847498)];
    [path addCurveToPoint:CGPointMake(300, 200) controlPoint1:CGPointMake(200, 244.77152502) controlPoint2:CGPointMake(244.77152502, 200)];
    [path closePath];

    XCTAssertFalse([path changesPositionDuringElement:0]);
    XCTAssertTrue([path changesPositionDuringElement:1]);
    XCTAssertTrue([path changesPositionDuringElement:2]);
    XCTAssertTrue([path changesPositionDuringElement:3]);
    XCTAssertTrue([path changesPositionDuringElement:4]);
}

#pragma mark - Arcs

// An arc adds a line (or a move, on an empty path) to the arc's start, then one
// curve per quarter turn or less, and none for an arc with no sweep. These tests
// fill a path's caches, change it, and compare against a path built from the
// same CGPath, whose caches start empty.

- (UIBezierPath *)lineWithFilledCaches
{
    UIBezierPath *path = [UIBezierPath bezierPath];
    [path moveToPoint:CGPointMake(0, 0)];
    [path addLineToPoint:CGPointMake(10, 0)];

    XCTAssertEqual([path elementCount], 2);
    [path elementAtIndex:1];
    [path bounds];
    [path lastPoint];

    return path;
}

- (BOOL)pathHasCurve:(UIBezierPath *)path
{
    __block BOOL hasCurve = NO;
    [[UIBezierPath bezierPathWithCGPath:path.CGPath] iteratePathWithBlock:^(CGPathElement element, NSUInteger idx) {
        hasCurve = hasCurve || element.type == kCGPathElementAddCurveToPoint;
    }];
    return hasCurve;
}

// Fills the count, element, bounds, first point and last point caches.
- (void)fillCachesOfPath:(UIBezierPath *)path
{
    NSInteger count = [path elementCount];
    if (count > 0) {
        [path elementAtIndex:count - 1];
    }
    [path bounds];
    [path firstPoint];
    [path lastPoint];
}

- (void)assertCachesOfPathMatchCGPath:(UIBezierPath *)path
{
    UIBezierPath *fresh = [UIBezierPath bezierPathWithCGPath:path.CGPath];

    NSInteger count = [fresh elementCount];
    XCTAssertEqual([path elementCount], count);
    if ([path elementCount] == count) {
        for (NSInteger i = 0; i < count; i++) {
            CGPathElement element = [path elementAtIndex:i];
            CGPathElement expected = [fresh elementAtIndex:i];
            XCTAssertEqual(element.type, expected.type, @"element %ld", (long)i);
            if (element.type != expected.type) {
                continue;
            }
            for (NSInteger p = 0; p < [UIBezierPath numberOfPointsForElement:expected]; p++) {
                XCTAssertTrue(CGPointEqualToPoint(element.points[p], expected.points[p]), @"element %ld point %ld", (long)i, (long)p);
            }
        }
    }

    XCTAssertTrue(CGRectEqualToRect([path bounds], [fresh bounds]), @"bounds %@ should be %@", NSStringFromCGRect([path bounds]), NSStringFromCGRect([fresh bounds]));
    XCTAssertTrue(CGPointEqualToPoint([path firstPoint], [fresh firstPoint]), @"firstPoint %@ should be %@", NSStringFromCGPoint([path firstPoint]), NSStringFromCGPoint([fresh firstPoint]));
    XCTAssertTrue(CGPointEqualToPoint([path lastPoint], [fresh lastPoint]), @"lastPoint %@ should be %@", NSStringFromCGPoint([path lastPoint]), NSStringFromCGPoint([fresh lastPoint]));
}

- (void)testArcUpdatesElementCount
{
    UIBezierPath *path = [self lineWithFilledCaches];
    [path addArcWithCenter:CGPointMake(100, 100) radius:50 startAngle:0 endAngle:2 * M_PI clockwise:YES];

    XCTAssertGreaterThan([[UIBezierPath bezierPathWithCGPath:path.CGPath] elementCount], 3, @"the arc should add more than one element");
    [self assertCachesOfPathMatchCGPath:path];
}

- (void)testElementCountExtendsCachedPrefixAndTracksTrailingMove
{
    UIBezierPath *path = [self lineWithFilledCaches];
    CGPathElement first = [path elementAtIndex:0];

    UIBezierPath *suffix = [UIBezierPath bezierPath];
    [suffix moveToPoint:CGPointMake(20, 20)];
    [suffix addLineToPoint:CGPointMake(30, 20)];
    [suffix moveToPoint:CGPointMake(40, 40)];
    [path appendPath:suffix];

    // Recounting after an append should preserve the cached prefix and fill
    // only the three new elements (each with a points block).
    PBCacheStatistics beforeCount = [UIBezierPath mmpb_cacheStatistics];
    XCTAssertEqual([path elementCount], 5);
    PBCacheStatistics afterCount = [UIBezierPath mmpb_cacheStatistics];
    XCTAssertEqual(afterCount.liveAllocations, beforeCount.liveAllocations + 6);
    XCTAssertEqual([path elementAtIndex:0].points, first.points);
    XCTAssertEqual([path elementAtIndex:4].type, kCGPathElementMoveToPoint);
    XCTAssertTrue(CGPointEqualToPoint([path elementAtIndex:4].points[0], CGPointMake(40, 40)));
    XCTAssertEqual([path elementCount], 5);
    XCTAssertEqual([UIBezierPath mmpb_cacheStatistics].liveAllocations, afterCount.liveAllocations);

    // The recount must remember that the last element is a move so UIKit's
    // replacement of that move leaves the element count unchanged.
    [path moveToPoint:CGPointMake(50, 50)];
    XCTAssertEqual([path elementCount], 5);
    XCTAssertEqual([path elementAtIndex:4].type, kCGPathElementMoveToPoint);
    XCTAssertTrue(CGPointEqualToPoint([path elementAtIndex:4].points[0], CGPointMake(50, 50)));
    [self assertCachesOfPathMatchCGPath:path];
}

- (void)testArcOnEmptyPath
{
    UIBezierPath *path = [UIBezierPath bezierPath];
    [self fillCachesOfPath:path];
    [path addArcWithCenter:CGPointMake(100, 100) radius:50 startAngle:0 endAngle:M_PI clockwise:YES];

    XCTAssertTrue([self pathHasCurve:path]);
    [self assertCachesOfPathMatchCGPath:path];
}

- (void)testArcAfterMove
{
    UIBezierPath *path = [UIBezierPath bezierPath];
    [path moveToPoint:CGPointMake(0, 0)];
    [self fillCachesOfPath:path];
    [path addArcWithCenter:CGPointMake(100, 100) radius:50 startAngle:0 endAngle:M_PI clockwise:YES];

    XCTAssertTrue([self pathHasCurve:path]);
    [self assertCachesOfPathMatchCGPath:path];
}

// A progress ring at 0%: an arc with no sweep adds only a move to its start.
- (UIBezierPath *)zeroSweepArc
{
    UIBezierPath *path = [UIBezierPath bezierPath];
    [path addArcWithCenter:CGPointMake(100, 100) radius:50 startAngle:0 endAngle:0 clockwise:YES];

    UIBezierPath *fresh = [UIBezierPath bezierPathWithCGPath:path.CGPath];
    XCTAssertEqual([fresh elementCount], 1);
    if ([fresh elementCount] == 1) {
        CGPathElement move = [fresh elementAtIndex:0];
        XCTAssertEqual(move.type, kCGPathElementMoveToPoint);
        if (move.type == kCGPathElementMoveToPoint) {
            XCTAssertTrue(CGPointEqualToPoint(move.points[0], CGPointMake(150, 100)), @"%@", NSStringFromCGPoint(move.points[0]));
        }
    }

    return path;
}

- (void)testZeroSweepArcOnEmptyPathThenMove
{
    UIBezierPath *path = [self zeroSweepArc];
    [self fillCachesOfPath:path];
    // a move right after a move replaces it, so this must not add an element
    [path moveToPoint:CGPointMake(10, 10)];

    [self assertCachesOfPathMatchCGPath:path];
}

- (void)testZeroSweepArcFactoryThenRotate
{
    UIBezierPath *path = [UIBezierPath bezierPathWithArcCenter:CGPointMake(100, 100) radius:50 startAngle:0 endAngle:0 clockwise:YES];

    // Rotate before any element count or cache lookup can discover the trailing move.
    [path applyTransform:CGAffineTransformMakeRotation(M_PI_2)];

    // Inspect the actual CGPath elements without updating the element caches.
    __block NSUInteger count = 0;
    [path iteratePathWithBlock:^(CGPathElement element, NSUInteger idx) {
        count++;
        XCTAssertEqual(element.type, kCGPathElementMoveToPoint);
        if (element.type == kCGPathElementMoveToPoint) {
            XCTAssertEqualWithAccuracy(element.points[0].x, -100, DirectionTolerance);
            XCTAssertEqualWithAccuracy(element.points[0].y, 150, DirectionTolerance);
        }
    }];
    XCTAssertEqual(count, 1);
    XCTAssertEqualWithAccuracy(path.tangentAtEnd, 0, DirectionTolerance);
}

- (void)testZeroSweepArcOnEmptyPathThenFirstPointThenMove
{
    UIBezierPath *path = [self zeroSweepArc];
    // read firstPoint while the element count is still unknown
    [path firstPoint];
    [path moveToPoint:CGPointMake(10, 10)];

    XCTAssertTrue(CGPointEqualToPoint([path firstPoint], CGPointMake(10, 10)), @"%@", NSStringFromCGPoint([path firstPoint]));
    [self assertCachesOfPathMatchCGPath:path];
}

- (void)testZeroSweepArcUpdatesConnectingLineTangent
{
    UIBezierPath *path = [UIBezierPath bezierPath];
    [path moveToPoint:CGPointMake(200, 50)];
    [path addLineToPoint:CGPointMake(200, 100)];
    XCTAssertDirection(EndDirection(path), 0, 1);

    [path addArcWithCenter:CGPointMake(100, 100) radius:50 startAngle:0 endAngle:0 clockwise:YES];

    // UIKit draws only the leftward connecting line to the arc's start.
    UIBezierPath *fresh = [UIBezierPath bezierPathWithCGPath:path.CGPath];
    XCTAssertEqual([fresh elementCount], 3);
    if ([fresh elementCount] != 3) {
        return;
    }
    CGPathElement connector = [fresh elementAtIndex:2];
    XCTAssertEqual(connector.type, kCGPathElementAddLineToPoint);
    if (connector.type != kCGPathElementAddLineToPoint) {
        return;
    }
    XCTAssertTrue(CGPointEqualToPoint(connector.points[0], CGPointMake(150, 100)));
    XCTAssertDirection([fresh tangentOnPathAtElement:2 andTValue:1], -1, 0);
    XCTAssertDirection(EndDirection(path), -1, 0);
}

- (void)testMoveReplacingTheOnlyMoveOfACGPathUpdatesFirstPoint
{
    CGMutablePathRef cgPath = CGPathCreateMutable();
    CGPathMoveToPoint(cgPath, NULL, 50, 50);
    UIBezierPath *path = [UIBezierPath bezierPathWithCGPath:cgPath];
    CGPathRelease(cgPath);

    // a path made from a CGPath has no cached element count
    [path firstPoint];
    [path moveToPoint:CGPointMake(10, 10)];

    XCTAssertTrue(CGPointEqualToPoint([path firstPoint], CGPointMake(10, 10)), @"%@", NSStringFromCGPoint([path firstPoint]));
    [self assertCachesOfPathMatchCGPath:path];
}

- (void)testCloseAfterArcOnLaterSubpath
{
    CGMutablePathRef cgPath = CGPathCreateMutable();
    CGPathMoveToPoint(cgPath, NULL, 0, 0);
    CGPathAddLineToPoint(cgPath, NULL, 10, 0);
    CGPathMoveToPoint(cgPath, NULL, 100, 0);
    CGPathAddLineToPoint(cgPath, NULL, 110, 0);
    UIBezierPath *path = [UIBezierPath bezierPathWithCGPath:cgPath];
    CGPathRelease(cgPath);

    [self fillCachesOfPath:path];
    [path addArcWithCenter:CGPointMake(150, 50) radius:40 startAngle:0 endAngle:M_PI clockwise:YES];
    [path closePath];

    // closing the second subpath returns to its start, not the path's first point
    XCTAssertTrue(CGPointEqualToPoint([path lastPoint], CGPointMake(100, 0)), @"%@", NSStringFromCGPoint([path lastPoint]));
    [self assertCachesOfPathMatchCGPath:path];
}

- (void)testCloseOnLaterSubpathUpdatesLastPoint
{
    UIBezierPath *path = [UIBezierPath bezierPath];
    [path moveToPoint:CGPointMake(0, 0)];
    [path addLineToPoint:CGPointMake(10, 0)];
    [path moveToPoint:CGPointMake(100, 0)];
    [path addLineToPoint:CGPointMake(110, 0)];
    [path addLineToPoint:CGPointMake(110, 10)];
    [self fillCachesOfPath:path];
    [path closePath];

    XCTAssertTrue(CGPointEqualToPoint([path lastPoint], CGPointMake(100, 0)), @"%@", NSStringFromCGPoint([path lastPoint]));
    [self assertCachesOfPathMatchCGPath:path];
}

- (void)testArcUpdatesBounds
{
    UIBezierPath *path = [self lineWithFilledCaches];
    [path addArcWithCenter:CGPointMake(100, 100) radius:50 startAngle:0 endAngle:2 * M_PI clockwise:YES];

    CGRect expected = [[UIBezierPath bezierPathWithCGPath:path.CGPath] bounds];
    XCTAssertTrue(CGRectEqualToRect([path bounds], expected), @"%@ should be %@", NSStringFromCGRect([path bounds]), NSStringFromCGRect(expected));
}

- (void)testArcUpdatesLastPoint
{
    UIBezierPath *path = [self lineWithFilledCaches];
    // a quarter turn from angle 0 ends at the bottom of the circle, (100, 150)
    [path addArcWithCenter:CGPointMake(100, 100) radius:50 startAngle:0 endAngle:M_PI_2 clockwise:YES];

    XCTAssertEqualWithAccuracy([path lastPoint].x, 100, 0.0001);
    XCTAssertEqualWithAccuracy([path lastPoint].y, 150, 0.0001);
}

- (void)testAppendEmptyPathPreservesGeometryAndCaches
{
    UIBezierPath *path = [UIBezierPath bezierPath];
    [path moveToPoint:CGPointMake(10, 10)];
    [path addCurveToPoint:CGPointMake(30, 30) controlPoint1:CGPointMake(10, 20) controlPoint2:CGPointMake(20, 20)];
    [self fillCachesOfPath:path];
    UIBezierPath *flattened = [path bezierPathByFlatteningPathAndImmutable:YES];
    CGPathRef before = CGPathCreateCopy(path.CGPath);
    CGPoint lastPoint = [path lastPoint];
    CGFloat tangent = [path tangentAtEnd];
    XCTAssertTrue(CGPointEqualToPoint(lastPoint, CGPointMake(30, 30)));
    XCTAssertEqualWithAccuracy(tangent, M_PI_4, 0.0001);

    UIBezierPath *empty = [UIBezierPath bezierPath];
    [self fillCachesOfPath:empty];
    [path appendPath:empty];

    XCTAssertTrue(CGPathEqualToPath(path.CGPath, before));
    CGPathRelease(before);
    XCTAssertTrue(CGPointEqualToPoint([path lastPoint], lastPoint), @"%@ should be %@", NSStringFromCGPoint([path lastPoint]), NSStringFromCGPoint(lastPoint));
    XCTAssertEqualWithAccuracy([path tangentAtEnd], tangent, 0.0001);
    XCTAssertEqual([path bezierPathByFlatteningPathAndImmutable:YES], flattened);
    [self assertCachesOfPathMatchCGPath:path];
}

- (void)testMoveAfterArchivingAPathThatEndsInAMove
{
    UIBezierPath *path = [UIBezierPath bezierPath];
    [path moveToPoint:CGPointMake(0, 0)];
    [path addLineToPoint:CGPointMake(10, 0)];
    [path moveToPoint:CGPointMake(20, 20)];
    XCTAssertEqual([path elementCount], 3);

    NSData *data = [NSKeyedArchiver archivedDataWithRootObject:path requiringSecureCoding:NO error:nil];
    UIBezierPath *restored = [NSKeyedUnarchiver unarchivedObjectOfClass:[UIBezierPath class] fromData:data error:nil];

    // the decoded path keeps its element count: reading it doesn't walk the path,
    // which would fill the element cache
    PBCacheStatistics beforeCount = [UIBezierPath mmpb_cacheStatistics];
    XCTAssertEqual([restored elementCount], 3);
    XCTAssertEqual([UIBezierPath mmpb_cacheStatistics].liveAllocations, beforeCount.liveAllocations);

    // check the restored path through a copy, so its own caches stay as decoded
    UIBezierPath *check = [UIBezierPath bezierPathWithCGPath:restored.CGPath];
    XCTAssertEqual([check elementCount], 3);
    if ([check elementCount] == 3) {
        CGPathElement move = [check elementAtIndex:2];
        XCTAssertEqual(move.type, kCGPathElementMoveToPoint);
        if (move.type == kCGPathElementMoveToPoint) {
            XCTAssertTrue(CGPointEqualToPoint(move.points[0], CGPointMake(20, 20)), @"%@", NSStringFromCGPoint(move.points[0]));
        }
    }

    // UIKit replaces the trailing move instead of adding a second one
    [restored moveToPoint:CGPointMake(30, 30)];

    [self assertCachesOfPathMatchCGPath:restored];
}

- (void)testAppendPathOntoEmptyPathUpdatesFirstPoint
{
    UIBezierPath *path = [UIBezierPath bezierPath];
    // reading firstPoint caches a value even while the path is empty
    [self fillCachesOfPath:path];

    UIBezierPath *other = [UIBezierPath bezierPath];
    [other moveToPoint:CGPointMake(50, 50)];
    [other addLineToPoint:CGPointMake(60, 50)];
    [path appendPath:other];

    XCTAssertTrue(CGPointEqualToPoint([path firstPoint], CGPointMake(50, 50)), @"%@", NSStringFromCGPoint([path firstPoint]));
    [self assertCachesOfPathMatchCGPath:path];
}

- (void)testAppendCurveUpdatesPopulatedLineCaches
{
    UIBezierPath *path = [self lineWithFilledCaches];
    XCTAssertTrue(path.isFlat);
    XCTAssertFalse(path.isClosed);
    XCTAssertEqual(path.length, 10);
    XCTAssertEqual(path.tangentAtEnd, 0);
    XCTAssertEqual([path subpathRangeForElement:1].length, 2);

    UIBezierPath *curve = [UIBezierPath bezierPath];
    [curve moveToPoint:CGPointMake(20, 0)];
    [curve addCurveToPoint:CGPointMake(40, 20) controlPoint1:CGPointMake(30, 0) controlPoint2:CGPointMake(40, 10)];
    [path appendPath:curve];

    XCTAssertFalse(path.isFlat);
    XCTAssertFalse(path.isClosed);
    XCTAssertEqualWithAccuracy(path.length, 10 + curve.length, 0.0001);
    XCTAssertEqualWithAccuracy(path.tangentAtEnd, M_PI_2, 0.0001);
    XCTAssertTrue(NSEqualRanges([path subpathRangeForElement:3], NSMakeRange(2, 2)));
    [self assertCachesOfPathMatchCGPath:path];
}

- (void)testAppendClosedPathOntoEmptyPathUpdatesIsClosed
{
    UIBezierPath *path = [UIBezierPath bezierPath];
    XCTAssertFalse([path isClosed]);

    UIBezierPath *other = [UIBezierPath bezierPathWithRect:CGRectMake(50, 50, 10, 10)];
    [path appendPath:other];

    XCTAssertTrue([path isClosed]);
}

- (void)testAppendPathWithUncachedClosureUpdatesIsClosed
{
    UIBezierPath *path = [UIBezierPath bezierPath];
    [path moveToPoint:CGPointMake(0, 0)];
    [path addLineToPoint:CGPointMake(10, 0)];
    XCTAssertFalse([path isClosed]);

    UIBezierPath *rect = [UIBezierPath bezierPathWithRect:CGRectMake(50, 50, 10, 10)];
    UIBezierPath *other = [UIBezierPath bezierPathWithCGPath:rect.CGPath];
    [path appendPath:other];

    XCTAssertTrue([path isClosed]);
}

- (void)testAppendOpenPathPreservesIsClosed
{
    UIBezierPath *path = [UIBezierPath bezierPathWithRect:CGRectMake(50, 50, 10, 10)];
    XCTAssertTrue([path isClosed]);

    UIBezierPath *other = [UIBezierPath bezierPath];
    [other moveToPoint:CGPointMake(0, 0)];
    [other addLineToPoint:CGPointMake(10, 0)];
    [path appendPath:other];

    XCTAssertTrue([path isClosed]);
}

- (void)testMoveAfterMoveUpdatesCachedElement
{
    UIBezierPath *path = [UIBezierPath bezierPath];
    [path moveToPoint:CGPointMake(0, 0)];
    [path addLineToPoint:CGPointMake(10, 0)];
    [path moveToPoint:CGPointMake(20, 20)];
    [self fillCachesOfPath:path];
    // UIKit replaces a trailing move instead of adding a second one
    [path moveToPoint:CGPointMake(30, 30)];

    [self assertCachesOfPathMatchCGPath:path];
}

#pragma mark - Drawing after close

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

- (void)testLineLengthAfterClosingSecondSubpath
{
    UIBezierPath *path = [self pathWithClosedSecondSubpath];
    [path addLineToPoint:CGPointMake(-10, 70)];

    // Count the actual CGPath elements so an implicit move doesn't affect the index.
    UIBezierPath *fresh = [UIBezierPath bezierPathWithCGPath:path.CGPath];
    NSInteger line = fresh.elementCount - 1;
    XCTAssertEqual([fresh elementAtIndex:line].type, kCGPathElementAddLineToPoint);
    // From (20, 30) the displacement is (-30, 40).
    XCTAssertEqualWithAccuracy([fresh lengthOfElement:line withAcceptableError:kIntersectionPointPrecision], 50, 0.00001);
}

- (void)testQuadTangentAfterClosingSecondSubpath
{
    UIBezierPath *path = [self pathWithClosedSecondSubpath];
    [path addQuadCurveToPoint:CGPointMake(-10, 70) controlPoint:CGPointMake(20, 60)];

    UIBezierPath *fresh = [UIBezierPath bezierPathWithCGPath:path.CGPath];
    NSInteger curve = fresh.elementCount - 1;
    XCTAssertEqual([fresh elementAtIndex:curve].type, kCGPathElementAddQuadCurveToPoint);
    // The tangent points from (20, 30) toward the control point (20, 60).
    CGPoint tangent = [fresh tangentOnPathAtElement:curve andTValue:0];
    XCTAssertEqualWithAccuracy(tangent.x, 0, 0.00001);
    XCTAssertEqualWithAccuracy(tangent.y, 1, 0.00001);
}

@end
