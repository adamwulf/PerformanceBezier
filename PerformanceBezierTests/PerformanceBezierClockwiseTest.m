//
//  PerformanceBezierClockwiseTests.m
//  PerformanceBezier
//
//  Created by Adam Wulf on 1/7/14.
//  Copyright (c) 2014 Milestone Made, LLC. All rights reserved.
//

#import "PerformanceBezierAbstractTest.h"
#import <XCTest/XCTest.h>

@interface PerformanceBezierClockwiseTest : PerformanceBezierAbstractTest

@end

@implementation PerformanceBezierClockwiseTest

- (void)setUp
{
    [super setUp];
    // Put setup code here; it will be run once, before the first test case.
}

- (void)tearDown
{
    // Put teardown code here; it will be run once, after the last test case.
    [super tearDown];
}

- (void)testClosedTriangleAreaAndWinding
{
    UIBezierPath *path = [UIBezierPath bezierPath];
    [path moveToPoint:CGPointMake(10, 10)];
    [path addLineToPoint:CGPointMake(16, 10)];
    [path addLineToPoint:CGPointMake(16, 14)];
    [path closePath];

    XCTAssertEqual(path.area, 12);
    XCTAssertTrue(path.isClockwise);
}

- (void)testLinearCounterClockwise
{
    UIBezierPath *simplePath = [UIBezierPath bezierPath];
    [simplePath moveToPoint:CGPointMake(100, 100)];
    [simplePath addLineToPoint:CGPointMake(200, 100)];
    [simplePath addLineToPoint:CGPointMake(200, 99)];

    XCTAssertTrue(![simplePath isClockwise], @"clockwise is correct");
}

- (void)testLinearClockwise
{
    UIBezierPath *simplePath = [UIBezierPath bezierPath];
    [simplePath moveToPoint:CGPointMake(100, 100)];
    [simplePath addLineToPoint:CGPointMake(200, 100)];
    [simplePath addLineToPoint:CGPointMake(200, 101)];

    XCTAssertTrue(![simplePath isClockwise], @"clockwise is correct");
}

- (void)testLinearEmptyShape
{
    UIBezierPath *simplePath = [UIBezierPath bezierPath];
    [simplePath moveToPoint:CGPointMake(100, 100)];
    [simplePath addLineToPoint:CGPointMake(200, 100)];
    [simplePath addLineToPoint:CGPointMake(200, 101)];
    [simplePath closePath];

    XCTAssertTrue([simplePath isClockwise], @"clockwise is correct");
}

- (void)testLinearEmptyShape2
{
    UIBezierPath *simplePath = [UIBezierPath bezierPath];
    [simplePath moveToPoint:CGPointMake(100, 100)];
    [simplePath addLineToPoint:CGPointMake(200, 100)];
    [simplePath addLineToPoint:CGPointMake(200, 99)];
    [simplePath closePath];

    XCTAssertTrue(![simplePath isClockwise], @"clockwise is correct");
}

- (void)testSimpleClockwiseCurve
{
    UIBezierPath *simplePath = [UIBezierPath bezierPath];
    [simplePath moveToPoint:CGPointMake(100, 100)];
    [simplePath addCurveToPoint:CGPointMake(200, 100) controlPoint1:CGPointMake(100, 0) controlPoint2:CGPointMake(200, 0)];

    XCTAssertTrue([simplePath isClockwise], @"clockwise is correct");
}

- (void)testSimpleCounterClockwiseCurve
{
    UIBezierPath *simplePath = [UIBezierPath bezierPath];
    [simplePath moveToPoint:CGPointMake(100, 100)];
    [simplePath addCurveToPoint:CGPointMake(200, 100) controlPoint1:CGPointMake(100, 200) controlPoint2:CGPointMake(200, 200)];

    XCTAssertTrue(![simplePath isClockwise], @"clockwise is correct");
}

- (void)testSimplePath
{
    UIBezierPath *simplePath = [UIBezierPath bezierPathWithArcCenter:CGPointZero radius:10 startAngle:0 endAngle:M_PI clockwise:YES];

    XCTAssertTrue([simplePath isClockwise], @"clockwise is correct");
}

- (void)testSimplePath2
{
    UIBezierPath *simplePath = [UIBezierPath bezierPathWithArcCenter:CGPointZero radius:10 startAngle:0 endAngle:M_PI clockwise:NO];

    XCTAssertTrue(![simplePath isClockwise], @"clockwise is correct");
}

- (void)testComplexPath
{
    XCTAssertTrue([self.complexShape isClockwise], @"clockwise is correct");
}

- (void)testReversedComplexPath
{
    XCTAssertTrue(![[self.complexShape bezierPathByReversingPath] isClockwise], @"clockwise is correct");
}

- (void)testFirstAndLastPointRect
{
    // This is an example of a functional test case.

    UIBezierPath *path1 = [UIBezierPath bezierPathWithRect:CGRectMake(10, 10, 20, 20)];
    XCTAssertEqual([path1 elementCount], 5, "element count is correct");
    XCTAssertEqual([path1 firstPoint].x, (CGFloat)10, "element count is correct");
    XCTAssertEqual([path1 firstPoint].y, (CGFloat)10, "element count is correct");
    XCTAssertEqual([path1 lastPoint].x, (CGFloat)10, "element count is correct");
    XCTAssertEqual([path1 lastPoint].y, (CGFloat)10, "element count is correct");
}

- (void)testFirstAndLastPointLine
{
    // This is an example of a functional test case.

    UIBezierPath *path1 = [UIBezierPath bezierPath];
    [path1 moveToPoint:CGPointMake(10, 10)];
    [path1 addLineToPoint:CGPointMake(30, 30)];
    XCTAssertEqual([path1 elementCount], 2, "element count is correct");
    XCTAssertEqual([path1 firstPoint].x, (CGFloat)10, "element count is correct");
    XCTAssertEqual([path1 firstPoint].y, (CGFloat)10, "element count is correct");
    XCTAssertEqual([path1 lastPoint].x, (CGFloat)30, "element count is correct");
    XCTAssertEqual([path1 lastPoint].y, (CGFloat)30, "element count is correct");
}


- (void)testFirstAndLastPointCurve
{
    // This is an example of a functional test case.

    UIBezierPath *path1 = [UIBezierPath bezierPath];
    [path1 moveToPoint:CGPointMake(10, 10)];
    [path1 addCurveToPoint:CGPointMake(30, 30) controlPoint1:CGPointMake(15, 15) controlPoint2:CGPointMake(25, 25)];
    XCTAssertEqual([path1 elementCount], 2, "element count is correct");
    XCTAssertEqual([path1 firstPoint].x, (CGFloat)10, "element count is correct");
    XCTAssertEqual([path1 firstPoint].y, (CGFloat)10, "element count is correct");
    XCTAssertEqual([path1 lastPoint].x, (CGFloat)30, "element count is correct");
    XCTAssertEqual([path1 lastPoint].y, (CGFloat)30, "element count is correct");
}

- (void)testFirstAndLastPointQuadCurve
{
    // This is an example of a functional test case.

    UIBezierPath *path1 = [UIBezierPath bezierPath];
    [path1 moveToPoint:CGPointMake(10, 10)];
    [path1 addQuadCurveToPoint:CGPointMake(30, 30) controlPoint:CGPointMake(20, 20)];
    XCTAssertEqual([path1 elementCount], 2, "element count is correct");
    XCTAssertEqual([path1 firstPoint].x, (CGFloat)10, "element count is correct");
    XCTAssertEqual([path1 firstPoint].y, (CGFloat)10, "element count is correct");
    XCTAssertEqual([path1 lastPoint].x, (CGFloat)30, "element count is correct");
    XCTAssertEqual([path1 lastPoint].y, (CGFloat)30, "element count is correct");
}

- (void)testFirstAndLastPointMoveTo
{
    // This is an example of a functional test case.

    UIBezierPath *path1 = [UIBezierPath bezierPath];
    [path1 moveToPoint:CGPointMake(10, 10)];
    XCTAssertEqual([path1 elementCount], 1, "element count is correct");
    XCTAssertEqual([path1 firstPoint].x, (CGFloat)10, "element count is correct");
    XCTAssertEqual([path1 firstPoint].y, (CGFloat)10, "element count is correct");
    XCTAssertEqual([path1 lastPoint].x, (CGFloat)10, "element count is correct");
    XCTAssertEqual([path1 lastPoint].y, (CGFloat)10, "element count is correct");
}

- (void)testFirstAndLastPointMoveTo2
{
    // This is an example of a functional test case.

    UIBezierPath *path1 = [UIBezierPath bezierPathWithRect:CGRectMake(10, 10, 20, 20)];
    [path1 moveToPoint:CGPointMake(50, 50)];
    XCTAssertEqual([path1 elementCount], 6, "element count is correct");
    XCTAssertEqual([path1 firstPoint].x, (CGFloat)10, "element count is correct");
    XCTAssertEqual([path1 firstPoint].y, (CGFloat)10, "element count is correct");
    XCTAssertEqual([path1 lastPoint].x, (CGFloat)50, "element count is correct");
    XCTAssertEqual([path1 lastPoint].y, (CGFloat)50, "element count is correct");
}

- (void)testSquareArea
{
    // This is an example of a functional test case.

    UIBezierPath *path1 = [UIBezierPath bezierPathWithRect:CGRectMake(0, 0, 20, 20)];
    XCTAssertEqual([path1 area], 400, "area is correct");
}

- (void)testCircleArea
{
    const CGFloat radius = 10;
    UIBezierPath *circle = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(0, 0, 2 * radius, 2 * radius)];

    // UIKit's standard quarter-circle cubic deviates radially by at most 0.0273% of the radius.
    // Allow 0.03% for the cubic plus the default chord tolerance from UIBezierPath+Ahmed.
    const CGFloat idealFlatness = 0.01;
    const CGFloat radialError = 0.0003 * radius + idealFlatness;
    // The outer ring between r and r + radialError bounds the area change in either direction.
    const CGFloat circumference = 2 * M_PI * radius;
    const CGFloat areaError = circumference * radialError + M_PI * radialError * radialError;
    XCTAssertEqualWithAccuracy([circle area], M_PI * radius * radius, areaError);
}

- (void)testInvalidClose
{
    UIBezierPath *path1 = [UIBezierPath bezierPath];
    [path1 closePath];

    XCTAssert([path1 isEqualToBezierPath:[UIBezierPath bezierPath]]);
    XCTAssertEqual([path1 elementCount], 0);

    path1 = [UIBezierPath bezierPath];
    [path1 moveToPoint:CGPointMake(10, 10)];
    [path1 addLineToPoint:CGPointMake(100, 100)];
    [path1 closePath];
    [path1 closePath];

    UIBezierPath *other = [UIBezierPath bezierPath];
    [other moveToPoint:CGPointMake(10, 10)];
    [other addLineToPoint:CGPointMake(100, 100)];
    [other closePath];

    XCTAssert([path1 isEqualToBezierPath:other]);
    XCTAssertEqual([path1 elementCount], 3);
}

@end
