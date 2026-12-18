//
//  PerformanceBezierUtilTest.m
//  PerformanceBezierTests
//
//  Created by Adam Wulf on 11/25/20.
//  Copyright © 2020 Milestone Made. All rights reserved.
//

#import <XCTest/XCTest.h>
#import "PerformanceBezierAbstractTest.h"

@interface PerformanceBezierUtilTest : PerformanceBezierAbstractTest

@end

// encodes replacement in place of each object that matches, to build a malformed archive
@interface PBSubstitutingArchiverDelegate : NSObject <NSKeyedArchiverDelegate>
@property(nonatomic, copy) BOOL (^matches)(id object);
@property(nonatomic, strong) id replacement;
@property(nonatomic, assign) NSUInteger substitutions;
@end

@implementation PBSubstitutingArchiverDelegate

- (id)archiver:(NSKeyedArchiver *)archiver willEncodeObject:(id)object
{
    if (self.matches(object)) {
        self.substitutions += 1;
        return self.replacement;
    }
    return object;
}

@end

// records the classes each key is decoded with
@interface PBRecordingUnarchiver : NSKeyedUnarchiver
@property(nonatomic, strong) NSMutableDictionary<NSString *, NSSet<Class> *> *classesForKey;
@end

@implementation PBRecordingUnarchiver

- (id)decodeObjectOfClasses:(NSSet<Class> *)classes forKey:(NSString *)key
{
    if (!self.classesForKey) {
        self.classesForKey = [NSMutableDictionary dictionary];
    }
    self.classesForKey[key] = classes;
    return [super decodeObjectOfClasses:classes forKey:key];
}

@end

typedef struct {
    CGPoint start;
    CGPoint lastCorner;
    BOOL closed;
} PBRectClosingEdge;

static void recordRectClosingEdge(void *info, const CGPathElement *element)
{
    PBRectClosingEdge *edge = info;
    if (element->type == kCGPathElementMoveToPoint) {
        edge->start = edge->lastCorner = element->points[0];
    } else if (element->type == kCGPathElementAddLineToPoint) {
        // UIKit may draw the line back to the start explicitly before closing.
        if (!CGPointEqualToPoint(element->points[0], edge->start)) {
            edge->lastCorner = element->points[0];
        }
    } else if (element->type == kCGPathElementCloseSubpath) {
        edge->closed = YES;
    }
}

@implementation PerformanceBezierUtilTest {
    BOOL _failOnWarnings;
}

// Foundation reports decoding a class that isn't allowed as a warning, which
// doesn't fail the test. A test that sets _failOnWarnings fails on any warning.
- (void)recordIssue:(XCTIssue *)issue
{
    if (_failOnWarnings && issue.severity == XCTIssueSeverityWarning) {
        XCTMutableIssue *failure = [issue mutableCopy];
        failure.severity = XCTIssueSeverityError;
        issue = failure;
    }
    [super recordIssue:issue];
}

- (void)testRectFactoryTangentAtEndMatchesClosingEdge
{
    UIBezierPath *path = [UIBezierPath bezierPathWithRect:CGRectMake(10, 20, 30, 40)];
    PBRectClosingEdge edge = {0};
    CGPathApply(path.CGPath, &edge, recordRectClosingEdge);
    if (!edge.closed || CGPointEqualToPoint(edge.start, edge.lastCorner)) {
        XCTFail(@"Expected a rectangle with a nonzero closing edge");
        return;
    }

    CGFloat expected = atan2(edge.start.y - edge.lastCorner.y, edge.start.x - edge.lastCorner.x);
    XCTAssertEqualWithAccuracy(path.tangentAtEnd, expected, 0.0001);
}

- (void)testSetCGPathReplacesCachedGeometry
{
    UIBezierPath *path = [UIBezierPath bezierPath];
    [path moveToPoint:CGPointZero];
    [path addLineToPoint:CGPointZero];
    [path addCurveToPoint:CGPointMake(30, 0) controlPoint1:CGPointMake(10, 20) controlPoint2:CGPointMake(20, 20)];
    [path closePath];
    NSMutableDictionary *userInfo = path.userInfo;
    userInfo[@"key"] = @"value";
    path.lineWidth = 7;

    XCTAssertEqual(path.elementCount, 4);
    XCTAssertFalse([path changesPositionDuringElement:1]);
    XCTAssertEqual([path subpathRangeForElement:1].length, 4);
    XCTAssertTrue(path.isClosed);
    XCTAssertTrue(CGPointEqualToPoint(path.firstPoint, path.lastPoint));
    XCTAssertGreaterThan(path.length, 30);
    XCTAssertGreaterThan(path.bounds.size.width, 0);
    XCTAssertGreaterThan(path.bezierPathByFlatteningPath.elementCount, 4);

    UIBezierPath *line = [UIBezierPath bezierPath];
    [line moveToPoint:CGPointMake(100, 100)];
    [line addLineToPoint:CGPointMake(103, 104)];
    UIBezierPath *fresh = [UIBezierPath bezierPathWithCGPath:line.CGPath];
    path.CGPath = line.CGPath;

    XCTAssertTrue(CGPathEqualToPath(path.CGPath, fresh.CGPath));
    XCTAssertEqual(path.userInfo, userInfo);
    XCTAssertEqualObjects(path.userInfo[@"key"], @"value");
    XCTAssertEqual(path.lineWidth, 7);
    XCTAssertEqual(path.elementCount, fresh.elementCount);
    XCTAssertTrue(CGPointEqualToPoint([path elementAtIndex:1].points[0], [fresh elementAtIndex:1].points[0]));
    XCTAssertTrue(CGPointEqualToPoint(path.firstPoint, fresh.firstPoint));
    XCTAssertTrue(CGPointEqualToPoint(path.lastPoint, fresh.lastPoint));
    XCTAssertEqual(path.tangentAtEnd, fresh.tangentAtEnd);
    XCTAssertEqual(path.isClosed, fresh.isClosed);
    XCTAssertEqual(path.isFlat, fresh.isFlat);
    XCTAssertEqual([path changesPositionDuringElement:1], [fresh changesPositionDuringElement:1]);
    XCTAssertTrue(NSEqualRanges([path subpathRangeForElement:1], [fresh subpathRangeForElement:1]));
    XCTAssertEqual([path lengthOfElement:1 withAcceptableError:0.5], [fresh lengthOfElement:1 withAcceptableError:0.5]);
    XCTAssertEqual(path.length, fresh.length);
    XCTAssertTrue(CGRectEqualToRect(path.bounds, fresh.bounds));
    XCTAssertTrue(CGPathEqualToPath(path.bezierPathByFlatteningPath.CGPath, fresh.bezierPathByFlatteningPath.CGPath));
}

- (void)testSetCGPathReplacesFlatElementsWithCurveOfSameCount
{
    UIBezierPath *path = [UIBezierPath bezierPath];
    [path moveToPoint:CGPointZero];
    [path addLineToPoint:CGPointMake(10, 0)];
    XCTAssertEqual(path.length, 10);
    XCTAssertTrue(path.isFlat);

    UIBezierPath *curve = [UIBezierPath bezierPath];
    [curve moveToPoint:CGPointMake(1, 2)];
    [curve addCurveToPoint:CGPointMake(21, 2) controlPoint1:CGPointMake(1, 12) controlPoint2:CGPointMake(21, 12)];
    path.CGPath = curve.CGPath;

    XCTAssertEqual(path.elementCount, curve.elementCount);
    CGPathElement element = [path elementAtIndex:1];
    CGPathElement expected = [curve elementAtIndex:1];
    XCTAssertEqual(element.type, expected.type);
    if (element.type == expected.type) {
        for (NSInteger i = 0; i < [UIBezierPath numberOfPointsForElement:expected]; i++) {
            XCTAssertTrue(CGPointEqualToPoint(element.points[i], expected.points[i]));
        }
    }
    XCTAssertFalse(path.isFlat);
    XCTAssertEqual(path.length, curve.length);
    XCTAssertTrue(CGPathEqualToPath(path.bezierPathByFlatteningPath.CGPath, curve.bezierPathByFlatteningPath.CGPath));

    [path closePath];
    [curve closePath];
    XCTAssertEqual(path.elementCount, curve.elementCount);
    XCTAssertEqual(path.length, curve.length);
    XCTAssertTrue(CGPointEqualToPoint(path.lastPoint, curve.lastPoint));
}

- (void)testSetCGPathReleasesCachedElementsAndProperties
{
    UIBezierPath *path = [UIBezierPath bezierPathWithRect:CGRectMake(1, 2, 3, 4)];
    UIBezierPath *empty = [UIBezierPath bezierPath];
    PBCacheStatistics baseline = [UIBezierPath mmpb_cacheStatistics];
    @autoreleasepool {
        XCTAssertGreaterThan(path.length, 0);
        XCTAssertTrue([path changesPositionDuringElement:1]);
        XCTAssertEqual([path subpathRangeForElement:1].length, path.elementCount);
        XCTAssertGreaterThan([UIBezierPath mmpb_cacheStatistics].liveAllocations, baseline.liveAllocations);
        path.CGPath = empty.CGPath;
    }
    PBCacheStatistics after = [UIBezierPath mmpb_cacheStatistics];
    XCTAssertEqual(after.liveAllocations, baseline.liveAllocations);
    XCTAssertEqual(after.liveBytes, baseline.liveBytes);
    XCTAssertTrue(path.isEmpty);
    XCTAssertEqual(path.elementCount, 0);
}

- (void)testUserInfo
{
    UIBezierPath* simplePath = [UIBezierPath bezierPath];
    [[simplePath userInfo] setObject:@(10) forKey:@"anykey"];
    [simplePath moveToPoint:CGPointMake(100, 100)];
    [simplePath addLineToPoint:CGPointMake(200, 100)];
    [simplePath addLineToPoint:CGPointMake(200, 99)];

    UIBezierPath *copiedPath = [simplePath copy];
    UIBezierPath *trimmedPath = [simplePath bezierPathByTrimmingToElement:1 andTValue:.75];

    XCTAssertNotNil([[simplePath userInfo] objectForKey:@"anykey"]);
    XCTAssertEqualObjects(@(10), [[simplePath userInfo] objectForKey:@"anykey"]);
    XCTAssertEqualObjects([[copiedPath userInfo] objectForKey:@"anykey"], [[simplePath userInfo] objectForKey:@"anykey"]);
    XCTAssertEqualObjects([[trimmedPath userInfo] objectForKey:@"anykey"], [[simplePath userInfo] objectForKey:@"anykey"]);

    [[simplePath userInfo] setObject:@(20) forKey:@"otherKey"];
    XCTAssertEqualObjects(@(20), [[simplePath userInfo] objectForKey:@"otherKey"]);
    XCTAssertNil([[copiedPath userInfo] objectForKey:@"otherKey"]);
}

- (void)testUserInfoCopy
{
    UIBezierPath* simplePath = [UIBezierPath bezierPath];
    [[simplePath userInfo] setObject:@(10) forKey:@"anykey"];
    [simplePath moveToPoint:CGPointMake(100, 100)];
    [simplePath addLineToPoint:CGPointMake(200, 100)];
    [simplePath addLineToPoint:CGPointMake(200, 99)];

    UIBezierPath *copiedPath = [simplePath copy];

    [copiedPath applyTransform:CGAffineTransformMakeScale(2, 2)];

    [[simplePath userInfo] setObject:@(100) forKey:@"anykey"];

    // copied path has old value
    XCTAssertNotNil([[simplePath userInfo] objectForKey:@"anykey"]);
    XCTAssertEqualObjects(@(100), [[simplePath userInfo] objectForKey:@"anykey"]);
    XCTAssertEqualObjects(@(10), [[copiedPath userInfo] objectForKey:@"anykey"]);
}

- (void)testUserInfoArchiving
{
    UIBezierPath* simplePath = [UIBezierPath bezierPath];
    [simplePath moveToPoint:CGPointMake(100, 100)];
    [simplePath addLineToPoint:CGPointMake(200, 100)];
    [simplePath addLineToPoint:CGPointMake(200, 99)];
    [[simplePath userInfo] setObject:[UIColor blackColor] forKey:@"color"];

    NSData *data = [NSKeyedArchiver archivedDataWithRootObject:simplePath requiringSecureCoding:NO error:nil];
    NSKeyedUnarchiver *unarchiver = [[NSKeyedUnarchiver alloc] initForReadingFromData:data error:nil];
    unarchiver.requiresSecureCoding = NO;
    UIBezierPath *path = [unarchiver decodeObjectForKey:NSKeyedArchiveRootObjectKey];

    XCTAssertNotNil(path);
    XCTAssertEqualObjects([[path userInfo] objectForKey:@"color"], [UIColor blackColor]);
}

- (void)testUserInfoArchivingBounds
{
    UIBezierPath* simplePath = [UIBezierPath bezierPath];
    [simplePath moveToPoint:CGPointMake(100, 100)];
    [simplePath addLineToPoint:CGPointMake(200, 100)];
    [simplePath addLineToPoint:CGPointMake(200, 99)];
    [[simplePath userInfo] setObject:[UIColor blackColor] forKey:@"color"];

    CGRect bounds = [simplePath bounds];
    NSData *data = [NSKeyedArchiver archivedDataWithRootObject:simplePath requiringSecureCoding:NO error:nil];
    NSKeyedUnarchiver *unarchiver = [[NSKeyedUnarchiver alloc] initForReadingFromData:data error:nil];
    unarchiver.requiresSecureCoding = NO;
    UIBezierPath *path = [unarchiver decodeObjectForKey:NSKeyedArchiveRootObjectKey];

    XCTAssertNotNil(path);
    XCTAssertEqualObjects([[path userInfo] objectForKey:@"color"], [UIColor blackColor]);
    XCTAssert(CGRectEqualToRect(bounds, [path bounds]));
    XCTAssert(CGRectEqualToRect(bounds, CGRectMake(100, 99, 100, 1)));

    [path addLineToPoint:CGPointMake(200, 98)];

    bounds = [path bounds];
    XCTAssert(CGRectEqualToRect(bounds, [path bounds]));
    XCTAssert(CGRectEqualToRect(bounds, CGRectMake(100, 98, 100, 2)));
}

- (void)testUserInfoArchiving2
{
    UIColor *color = [UIColor colorWithRed:255 green:128 blue:234 alpha:0.43];
    UIBezierPath* simplePath = [UIBezierPath bezierPath];
    [simplePath moveToPoint:CGPointMake(100, 100)];
    [simplePath addLineToPoint:CGPointMake(200, 100)];
    [simplePath addLineToPoint:CGPointMake(200, 99)];
    [[simplePath userInfo] setObject:color forKey:@"color"];

    NSData *data = [NSKeyedArchiver archivedDataWithRootObject:simplePath requiringSecureCoding:NO error:nil];
    NSKeyedUnarchiver *unarchiver = [[NSKeyedUnarchiver alloc] initForReadingFromData:data error:nil];
    unarchiver.requiresSecureCoding = NO;
    UIBezierPath *path = [unarchiver decodeObjectForKey:NSKeyedArchiveRootObjectKey];

    XCTAssertNotNil(path);
    XCTAssertEqualObjects([[path userInfo] objectForKey:@"color"], color);
}

typedef struct {
    CGPoint start;
    CGPoint end;
    CGPoint control;
    CGPathElementType previousType;
    CGPathElementType lastType;
} PBOvalTerminalGeometry;

static void recordOvalTerminalGeometry(void *info, const CGPathElement *element)
{
    PBOvalTerminalGeometry *geometry = info;
    geometry->previousType = geometry->lastType;
    geometry->lastType = element->type;
    if (element->type == kCGPathElementMoveToPoint) {
        geometry->start = element->points[0];
    } else if (element->type == kCGPathElementAddCurveToPoint) {
        geometry->control = element->points[1];
        geometry->end = element->points[2];
    }
}

- (void)testOvalFactoryTangentAtEndMatchesTerminalCubic
{
    UIBezierPath *path = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(10, 20, 30, 40)];
    PBOvalTerminalGeometry geometry = {0};
    CGPathApply(path.CGPath, &geometry, recordOvalTerminalGeometry);

    XCTAssertEqual(geometry.lastType, kCGPathElementCloseSubpath);
    XCTAssertEqual(geometry.previousType, kCGPathElementAddCurveToPoint);
    // A zero-length close retains the incoming direction of the cubic.
    XCTAssertTrue(CGPointEqualToPoint(geometry.start, geometry.end));
    XCTAssertFalse(CGPointEqualToPoint(geometry.control, geometry.end));
    CGFloat expected = atan2(geometry.end.y - geometry.control.y, geometry.end.x - geometry.control.x);
    XCTAssertGreaterThan(fabs(expected), 0.0001);
    XCTAssertEqualWithAccuracy(path.tangentAtEnd, expected, 0.0001);
}

// requesting a length past the end of the curve drives the binary search's
// t value to exactly 1.0, which must not index past the 1000-slot length cache
- (void)testSubdivideAtLengthPastEndOfCurve
{
    CGPoint bez[4] = {CGPointMake(100, 100), CGPointMake(150, 100), CGPointMake(200, 100), CGPointMake(250, 100)};
    CGPoint left[4];
    CGPoint right[4];
    CGFloat cache[1001] = {0};

    [UIBezierPath subdivideBezier:bez intoLeft:left andRight:right atLength:200 withAcceptableError:0.5 withCache:cache];

    XCTAssertEqual(cache[1000], 0);
    XCTAssertEqual(left[3].x, 250);
    XCTAssertEqual(left[3].y, 100);
}

// a path archived with replacement encoded in place of each matching object, then securely decoded
- (UIBezierPath *)decodePath:(UIBezierPath *)path replacing:(BOOL (^)(id object))matches with:(id)replacement error:(NSError **)error
{
    PBSubstitutingArchiverDelegate *delegate = [[PBSubstitutingArchiverDelegate alloc] init];
    delegate.matches = matches;
    delegate.replacement = replacement;
    NSKeyedArchiver *archiver = [[NSKeyedArchiver alloc] initRequiringSecureCoding:YES];
    archiver.delegate = delegate;
    [archiver encodeObject:path forKey:NSKeyedArchiveRootObjectKey];
    [archiver finishEncoding];

    // the archive is malformed only if exactly the one object was replaced
    XCTAssertEqual(delegate.substitutions, 1);

    return [NSKeyedUnarchiver unarchivedObjectOfClasses:[NSSet setWithObjects:[UIBezierPath class], [UIColor class], nil]
                                               fromData:archiver.encodedData
                                                  error:error];
}

- (UIBezierPath *)pathWithUserInfo
{
    UIBezierPath *path = [UIBezierPath bezierPath];
    [path moveToPoint:CGPointMake(100, 100)];
    [path addLineToPoint:CGPointMake(200, 100)];
    [path addLineToPoint:CGPointMake(200, 99)];
    [[path userInfo] setObject:[UIColor blackColor] forKey:@"color"];
    return path;
}

- (void)testSecureDecodingSkipsAUserInfoThatIsNotADictionary
{
    UIBezierPath *original = [self pathWithUserInfo];

    NSError *error = nil;
    NSMutableDictionary *userInfo = [original userInfo];
    UIBezierPath *path = [self decodePath:original
                                replacing:^BOOL(id object) {
                                  return object == userInfo;
                                }
                                     with:@"not a dictionary"
                                    error:&error];

    XCTAssertNil(error);
    XCTAssertNotNil(path);
    XCTAssertEqual([[path userInfo] count], 0);
    XCTAssertEqual([path elementCount], 3);
}

- (void)testSecureDecodingSkipsPathPropertiesThatAreNotPathProperties
{
    UIBezierPath *original = [self pathWithUserInfo];
    XCTAssertEqual([original elementCount], 3);

    NSError *error = nil;
    // the properties class is internal, so match it by name
    Class propertiesClass = NSClassFromString(@"UIBezierPathProperties");
    XCTAssertNotNil(propertiesClass);
    UIBezierPath *path = [self decodePath:original
                                replacing:^BOOL(id object) {
                                  return [object isKindOfClass:propertiesClass];
                                }
                                     with:@"not path properties"
                                    error:&error];

    XCTAssertNil(error);
    XCTAssertNotNil(path);
    XCTAssertEqual([path elementCount], 3);
    XCTAssertTrue(CGPointEqualToPoint([path firstPoint], CGPointMake(100, 100)), @"%@", NSStringFromCGPoint([path firstPoint]));
    XCTAssertEqualObjects([[path userInfo] objectForKey:@"color"], [UIColor blackColor]);
}

// a string is allowed for the userInfo keys, and nowhere else
- (void)testSecureDecodingAllowsStringsOnlyInUserInfo
{
    NSError *error = nil;
    NSData *data = [NSKeyedArchiver archivedDataWithRootObject:[self pathWithUserInfo] requiringSecureCoding:YES error:&error];
    XCTAssertNil(error);
    PBRecordingUnarchiver *unarchiver = [[PBRecordingUnarchiver alloc] initForReadingFromData:data error:&error];
    XCTAssertNil(error);
    UIBezierPath *path = [unarchiver decodeObjectOfClasses:[NSSet setWithObjects:[UIBezierPath class], [UIColor class], nil]
                                                    forKey:NSKeyedArchiveRootObjectKey];
    [unarchiver finishDecoding];

    XCTAssertNotNil(path);
    XCTAssertEqualObjects([[path userInfo] objectForKey:@"color"], [UIColor blackColor]);
    NSSet<Class> *propertiesClasses = unarchiver.classesForKey[@"pathProperties"];
    NSSet<Class> *userInfoClasses = unarchiver.classesForKey[@"userInfo"];
    XCTAssertNotNil(propertiesClasses);
    XCTAssertNotNil(userInfoClasses);
    XCTAssertFalse([propertiesClasses containsObject:[NSString class]]);
    XCTAssertTrue([userInfoClasses containsObject:[NSString class]]);
}

- (void)testUserInfoSecureArchiving
{
    // the userInfo keys are strings, which decoding must allow by name
    _failOnWarnings = YES;
    if (@available(iOS 11.0, *)) {
        UIBezierPath* simplePath = [UIBezierPath bezierPath];
        [simplePath moveToPoint:CGPointMake(100, 100)];
        [simplePath addLineToPoint:CGPointMake(200, 100)];
        [simplePath addLineToPoint:CGPointMake(200, 99)];
        [[simplePath userInfo] setObject:[UIColor blackColor] forKey:@"color"];

        NSError *error = nil;
        NSData *data = [NSKeyedArchiver archivedDataWithRootObject:simplePath requiringSecureCoding:YES error:&error];

        XCTAssertNil(error);

        UIBezierPath *path = [NSKeyedUnarchiver unarchivedObjectOfClasses:[NSSet setWithObjects:[UIBezierPath class], [UIColor class], nil]
                                                                 fromData:data
                                                                    error:&error];

        XCTAssertNil(error);
        XCTAssertNotNil(path);
        XCTAssertEqualObjects([[path userInfo] objectForKey:@"color"], [UIColor blackColor]);
    }
}

static void recordCloseSubpath(void *info, const CGPathElement *element)
{
    if (element->type == kCGPathElementCloseSubpath) {
        BOOL *hasClose = info;
        *hasClose = YES;
    }
}

- (void)testRoundedRectFactoriesIsClosedMatchesCGPathElements
{
    CGRect rect = CGRectMake(10, 20, 30, 40);
    NSDictionary<NSString *, UIBezierPath *> *paths = @{
        @"cornerRadius" : [UIBezierPath bezierPathWithRoundedRect:rect cornerRadius:5],
        @"allCorners" : [UIBezierPath bezierPathWithRoundedRect:rect byRoundingCorners:UIRectCornerAllCorners cornerRadii:CGSizeMake(5, 5)],
        @"topLeft" : [UIBezierPath bezierPathWithRoundedRect:rect byRoundingCorners:UIRectCornerTopLeft cornerRadii:CGSizeMake(5, 5)]
    };
    for (NSString *name in paths) {
        UIBezierPath *path = paths[name];
        BOOL hasClose = NO;
        CGPathApply(path.CGPath, &hasClose, recordCloseSubpath);
        UIBezierPath *reconstructed = [UIBezierPath bezierPathWithCGPath:path.CGPath];

        XCTAssertEqual(reconstructed.isClosed, hasClose, @"%@ reconstructed from CGPath", name);
        XCTAssertEqual(path.isClosed, hasClose, @"%@ factory result", name);
    }
}

@end
