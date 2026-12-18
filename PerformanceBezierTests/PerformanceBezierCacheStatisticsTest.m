//
//  PerformanceBezierCacheStatisticsTest.m
//  PerformanceBezierTests
//
//  Created by Adam Wulf on 12/17/26.
//  Copyright © 2026 Milestone Made. All rights reserved.
//

#import <XCTest/XCTest.h>
#import <malloc/malloc.h>
#import "PerformanceBezierAbstractTest.h"
#import "UIBezierPath+CacheStatistics_Private.h"

// The counters are process-wide and other tests' paths are live too, so every
// test compares the counters before and after its own work. Path locals are
// NS_VALID_UNTIL_END_OF_SCOPE: optimized ARC could otherwise release a path
// after its last use but before the snapshot that follows it.

// Matches kDefaultCacheFloor and LengthCacheItem in UIBezierPathProperties.m.
static const size_t kCacheFloor = 16;
static const size_t kLengthCacheItemSize = 2 * sizeof(CGFloat);

// The size malloc gives a block of this many bytes; the counters record that size.
static NSInteger blockSize(size_t bytes)
{
    void *ptr = malloc(bytes);
    NSInteger size = (NSInteger)malloc_size(ptr);
    free(ptr);
    return size;
}

static NSInteger byteDelta(PBCacheStatistics from, PBCacheStatistics to)
{
    return (NSInteger)to.liveBytes - (NSInteger)from.liveBytes;
}

static NSInteger allocationDelta(PBCacheStatistics from, PBCacheStatistics to)
{
    return (NSInteger)to.liveAllocations - (NSInteger)from.liveAllocations;
}

@interface PerformanceBezierCacheStatisticsTest : PerformanceBezierAbstractTest

@end

@implementation PerformanceBezierCacheStatisticsTest

// A moveTo followed by segmentCount lineTos.
- (UIBezierPath *)lineWithSegmentCount:(NSInteger)segmentCount
{
    UIBezierPath *path = [UIBezierPath bezierPath];
    [path moveToPoint:CGPointMake(0, 0)];
    [self appendSegments:segmentCount toPath:path];
    return path;
}

- (void)appendSegments:(NSInteger)segmentCount toPath:(UIBezierPath *)path
{
    CGPoint last = [path lastPoint];
    for (NSInteger i = 1; i <= segmentCount; i++) {
        [path addLineToPoint:CGPointMake(last.x + i, last.y)];
    }
}

// Each cached moveTo or lineTo is two blocks: the element and its one point.
- (NSInteger)elementCacheBytesForLineElements:(NSInteger)elementCount
{
    return elementCount * (blockSize(sizeof(CGPathElement)) + blockSize(sizeof(CGPoint)));
}

- (void)testConcurrentSnapshotsKeepBytesAndAllocationsConsistent
{
    const size_t bytes = 256;
    const NSInteger bytesPerBlock = blockSize(bytes);
    const NSInteger writerCount = 2;
    dispatch_group_t writers = dispatch_group_create();
    dispatch_semaphore_t ready = dispatch_semaphore_create(0);
    dispatch_semaphore_t start = dispatch_semaphore_create(0);
    PBCacheStatistics baseline = [UIBezierPath mmpb_cacheStatistics];

    // Hold one block per writer until the reader has observed both.
    for (NSInteger i = 0; i < writerCount; i++) {
        dispatch_group_async(writers, dispatch_get_global_queue(QOS_CLASS_DEFAULT, 0), ^{
            void *block = MMPBCacheCalloc(1, bytes);
            dispatch_semaphore_signal(ready);
            dispatch_semaphore_wait(start, DISPATCH_TIME_FOREVER);
            MMPBCacheFree(block);
            for (NSInteger j = 0; j < 100000; j++) {
                MMPBCacheFree(MMPBCacheCalloc(1, bytes));
            }
        });
    }
    for (NSInteger i = 0; i < writerCount; i++) {
        dispatch_semaphore_wait(ready, DISPATCH_TIME_FOREVER);
    }
    PBCacheStatistics held = [UIBezierPath mmpb_cacheStatistics];
    for (NSInteger i = 0; i < writerCount; i++) {
        dispatch_semaphore_signal(start);
    }

    // Keep the first torn snapshot for diagnostics, but always join the writers.
    PBCacheStatistics sample = held;
    while (dispatch_group_wait(writers, DISPATCH_TIME_NOW) != 0) {
        sample = [UIBezierPath mmpb_cacheStatistics];
        if (byteDelta(baseline, sample) != allocationDelta(baseline, sample) * bytesPerBlock) {
            break;
        }
    }
    dispatch_group_wait(writers, DISPATCH_TIME_FOREVER);
    PBCacheStatistics released = [UIBezierPath mmpb_cacheStatistics];

    XCTAssertEqual(allocationDelta(baseline, held), writerCount);
    XCTAssertEqual(byteDelta(baseline, held), writerCount * bytesPerBlock);
    XCTAssertEqual(released.liveAllocations, baseline.liveAllocations);
    XCTAssertEqual(released.liveBytes, baseline.liveBytes);
    XCTAssertEqual(byteDelta(baseline, sample), allocationDelta(baseline, sample) * bytesPerBlock,
                   @"%ld live blocks of %ld bytes each", (long)allocationDelta(baseline, sample), (long)bytesPerBlock);
}

- (void)testElementCacheCountsEachCopiedElement
{
    NS_VALID_UNTIL_END_OF_SCOPE UIBezierPath *path = [self lineWithSegmentCount:4];

    PBCacheStatistics before = [UIBezierPath mmpb_cacheStatistics];
    [path elementAtIndex:0];
    PBCacheStatistics after = [UIBezierPath mmpb_cacheStatistics];

    // the first lookup caches all 5 elements
    XCTAssertEqual(allocationDelta(before, after), 10);
    XCTAssertEqual(byteDelta(before, after), [self elementCacheBytesForLineElements:5]);
}

- (void)testMoveAfterMoveFreesTheCachedMove
{
    NS_VALID_UNTIL_END_OF_SCOPE UIBezierPath *path = [self lineWithSegmentCount:2];
    [path moveToPoint:CGPointMake(20, 20)];
    [path elementAtIndex:0];

    // UIKit replaces the trailing move, so its cached copy is freed
    PBCacheStatistics before = [UIBezierPath mmpb_cacheStatistics];
    [path moveToPoint:CGPointMake(30, 30)];
    PBCacheStatistics after = [UIBezierPath mmpb_cacheStatistics];

    XCTAssertEqual(allocationDelta(before, after), -2);
    XCTAssertEqual(byteDelta(before, after), -[self elementCacheBytesForLineElements:1]);
}

- (void)testElementCountCountsMixedElements
{
    CGMutablePathRef cgPath = CGPathCreateMutable();
    CGPathMoveToPoint(cgPath, NULL, 0, 0);
    CGPathAddLineToPoint(cgPath, NULL, 10, 0);
    CGPathAddQuadCurveToPoint(cgPath, NULL, 15, 5, 10, 10);
    CGPathAddCurveToPoint(cgPath, NULL, 5, 15, 0, 15, 0, 10);
    CGPathCloseSubpath(cgPath);

    PBCacheStatistics baseline = [UIBezierPath mmpb_cacheStatistics];

    @autoreleasepool {
        // a path made from a CGPath has no cached element count, so
        // -elementCount walks the path and fills the element cache
        NS_VALID_UNTIL_END_OF_SCOPE UIBezierPath *path = [UIBezierPath bezierPathWithCGPath:cgPath];

        PBCacheStatistics before = [UIBezierPath mmpb_cacheStatistics];
        XCTAssertEqual([path elementCount], 5);
        PBCacheStatistics after = [UIBezierPath mmpb_cacheStatistics];

        // one block per element, plus one points block for each element that
        // has points: moveTo and lineTo 1 point, quad 2, curve 3, close none
        NSInteger expectedBytes = 5 * blockSize(sizeof(CGPathElement)) +
                                  2 * blockSize(sizeof(CGPoint)) +
                                  blockSize(2 * sizeof(CGPoint)) +
                                  blockSize(3 * sizeof(CGPoint));
        XCTAssertEqual(allocationDelta(before, after), 9);
        XCTAssertEqual(byteDelta(before, after), expectedBytes);
    }

    CGPathRelease(cgPath);

    PBCacheStatistics released = [UIBezierPath mmpb_cacheStatistics];
    XCTAssertEqual(released.liveAllocations, baseline.liveAllocations);
    XCTAssertEqual(released.liveBytes, baseline.liveBytes);
}

- (void)testLengthOfElementCountsLengthCaches
{
    NS_VALID_UNTIL_END_OF_SCOPE UIBezierPath *path = [self lineWithSegmentCount:4];
    [path elementAtIndex:0];

    PBCacheStatistics before = [UIBezierPath mmpb_cacheStatistics];
    [path lengthOfElement:1 withAcceptableError:0.5];
    PBCacheStatistics after = [UIBezierPath mmpb_cacheStatistics];

    // the element length cache and the total length cache, 16 entries each
    XCTAssertEqual(allocationDelta(before, after), 2);
    XCTAssertEqual(byteDelta(before, after), 2 * blockSize(kCacheFloor * kLengthCacheItemSize));
}

- (void)testLengthOfPathThroughElementCountsLengthCaches
{
    NS_VALID_UNTIL_END_OF_SCOPE UIBezierPath *path = [self lineWithSegmentCount:4];
    [path elementAtIndex:0];

    PBCacheStatistics before = [UIBezierPath mmpb_cacheStatistics];
    [path lengthOfPathThroughElement:4 withAcceptableError:0.5];
    PBCacheStatistics after = [UIBezierPath mmpb_cacheStatistics];

    XCTAssertEqual(allocationDelta(before, after), 2);
    XCTAssertEqual(byteDelta(before, after), 2 * blockSize(kCacheFloor * kLengthCacheItemSize));
}

- (void)testChangesPositionCountsPositionCache
{
    NS_VALID_UNTIL_END_OF_SCOPE UIBezierPath *path = [self lineWithSegmentCount:4];
    [path elementAtIndex:0];

    PBCacheStatistics before = [UIBezierPath mmpb_cacheStatistics];
    [path changesPositionDuringElement:1];
    PBCacheStatistics after = [UIBezierPath mmpb_cacheStatistics];

    XCTAssertEqual(allocationDelta(before, after), 1);
    XCTAssertEqual(byteDelta(before, after), blockSize(kCacheFloor * sizeof(ElementPositionChange)));
}

- (void)testSubpathRangeCountsRangeCache
{
    NS_VALID_UNTIL_END_OF_SCOPE UIBezierPath *path = [self lineWithSegmentCount:4];
    [path elementAtIndex:0];

    PBCacheStatistics before = [UIBezierPath mmpb_cacheStatistics];
    [path subpathRangeForElement:1];
    PBCacheStatistics after = [UIBezierPath mmpb_cacheStatistics];

    XCTAssertEqual(allocationDelta(before, after), 1);
    XCTAssertEqual(byteDelta(before, after), blockSize(kCacheFloor * sizeof(NSRange)));
}

- (void)testGrowingACacheCountsOldFreedAndNewAllocated
{
    PBCacheStatistics baseline = [UIBezierPath mmpb_cacheStatistics];

    @autoreleasepool {
        NS_VALID_UNTIL_END_OF_SCOPE UIBezierPath *path = [self lineWithSegmentCount:4];
        [path changesPositionDuringElement:1];
        [self appendSegments:95 toPath:path];
        [path elementAtIndex:99];

        PBCacheStatistics before = [UIBezierPath mmpb_cacheStatistics];
        // index 50 is past the 16-entry position cache, so it grows
        [path changesPositionDuringElement:50];
        PBCacheStatistics after = [UIBezierPath mmpb_cacheStatistics];

        // one block freed and one allocated, and the new block is larger
        XCTAssertEqual(allocationDelta(before, after), 0);
        XCTAssertGreaterThan(byteDelta(before, after), 0);
    }

    PBCacheStatistics released = [UIBezierPath mmpb_cacheStatistics];
    XCTAssertEqual(released.liveAllocations, baseline.liveAllocations);
    XCTAssertEqual(released.liveBytes, baseline.liveBytes);
}

- (void)testGrowingLengthCachesCountsOldFreedAndNewAllocated
{
    PBCacheStatistics baseline = [UIBezierPath mmpb_cacheStatistics];

    @autoreleasepool {
        NS_VALID_UNTIL_END_OF_SCOPE UIBezierPath *path = [self lineWithSegmentCount:4];
        // fills both length caches at 16 entries
        [path lengthOfElement:1 withAcceptableError:0.5];
        [self appendSegments:95 toPath:path];
        [path elementAtIndex:99];

        PBCacheStatistics before = [UIBezierPath mmpb_cacheStatistics];
        // index 50 is past both 16-entry caches, so the element length cache
        // and the total length cache both grow
        [path lengthOfElement:50 withAcceptableError:0.5];
        PBCacheStatistics after = [UIBezierPath mmpb_cacheStatistics];

        // every grow frees one block and allocates one larger block
        XCTAssertEqual(allocationDelta(before, after), 0);
        XCTAssertGreaterThan(byteDelta(before, after), 0);
    }

    PBCacheStatistics released = [UIBezierPath mmpb_cacheStatistics];
    XCTAssertEqual(released.liveAllocations, baseline.liveAllocations);
    XCTAssertEqual(released.liveBytes, baseline.liveBytes);
}

- (void)testApplyTransformFreesAllCaches
{
    NS_VALID_UNTIL_END_OF_SCOPE UIBezierPath *path = [self lineWithSegmentCount:4];
    @autoreleasepool {
        [path elementAtIndex:0];
        [path lengthOfElement:1 withAcceptableError:0.5];
        [path changesPositionDuringElement:1];
        [path subpathRangeForElement:1];
    }

    PBCacheStatistics before = [UIBezierPath mmpb_cacheStatistics];
    @autoreleasepool {
        [path applyTransform:CGAffineTransformMakeTranslation(10, 10)];
    }
    PBCacheStatistics after = [UIBezierPath mmpb_cacheStatistics];

    // the transform clears the element cache and replaces the path's
    // properties, which frees all four element-indexed caches
    NSInteger freedBytes = [self elementCacheBytesForLineElements:5] +
                           2 * blockSize(kCacheFloor * kLengthCacheItemSize) +
                           blockSize(kCacheFloor * sizeof(ElementPositionChange)) +
                           blockSize(kCacheFloor * sizeof(NSRange));
    XCTAssertEqual(allocationDelta(before, after), -14);
    XCTAssertEqual(byteDelta(before, after), -freedBytes);
}

- (void)testCopyIsBalanced
{
    NS_VALID_UNTIL_END_OF_SCOPE UIBezierPath *path = [self lineWithSegmentCount:4];
    [path elementAtIndex:0];
    [path lengthOfElement:1 withAcceptableError:0.5];
    [path changesPositionDuringElement:1];
    [path subpathRangeForElement:1];

    PBCacheStatistics before = [UIBezierPath mmpb_cacheStatistics];

    @autoreleasepool {
        NS_VALID_UNTIL_END_OF_SCOPE UIBezierPath *copy = [path copy];
        PBCacheStatistics during = [UIBezierPath mmpb_cacheStatistics];

        // a copy duplicates the element cache, and none of the other caches
        XCTAssertEqual(allocationDelta(before, during), 10);
        XCTAssertEqual(byteDelta(before, during), [self elementCacheBytesForLineElements:5]);
        XCTAssertEqual([copy elementCount], 5);
    }

    PBCacheStatistics after = [UIBezierPath mmpb_cacheStatistics];
    XCTAssertEqual(after.liveAllocations, before.liveAllocations);
    XCTAssertEqual(after.liveBytes, before.liveBytes);
}

- (void)testRemoveAllPointsIsBalanced
{
    PBCacheStatistics baseline = [UIBezierPath mmpb_cacheStatistics];

    @autoreleasepool {
        NS_VALID_UNTIL_END_OF_SCOPE UIBezierPath *path = [self lineWithSegmentCount:4];
        [path elementAtIndex:0];
        [path lengthOfElement:1 withAcceptableError:0.5];
        [path changesPositionDuringElement:1];
        [path subpathRangeForElement:1];

        PBCacheStatistics before = [UIBezierPath mmpb_cacheStatistics];
        [path removeAllPoints];
        PBCacheStatistics after = [UIBezierPath mmpb_cacheStatistics];

        // frees the element cache, both length caches and the position cache;
        // removeAllPoints keeps the subpath range cache's storage for reuse
        NSInteger freedBytes = [self elementCacheBytesForLineElements:5] +
                               2 * blockSize(kCacheFloor * kLengthCacheItemSize) +
                               blockSize(kCacheFloor * sizeof(ElementPositionChange));
        XCTAssertEqual(allocationDelta(before, after), -13);
        XCTAssertEqual(byteDelta(before, after), -freedBytes);

        // refill the caches so releasing the path has to free them too
        [path moveToPoint:CGPointMake(0, 0)];
        [self appendSegments:20 toPath:path];
        [path lengthOfElement:18 withAcceptableError:0.5];
        [path changesPositionDuringElement:18];
        [path subpathRangeForElement:18];
    }

    PBCacheStatistics released = [UIBezierPath mmpb_cacheStatistics];
    XCTAssertEqual(released.liveAllocations, baseline.liveAllocations);
    XCTAssertEqual(released.liveBytes, baseline.liveBytes);
}

- (void)testReleasingPathsReturnsToBaseline
{
    PBCacheStatistics baseline = [UIBezierPath mmpb_cacheStatistics];

    @autoreleasepool {
        NS_VALID_UNTIL_END_OF_SCOPE UIBezierPath *path = [UIBezierPath bezierPath];
        for (NSInteger s = 0; s < 20; s++) {
            [path moveToPoint:CGPointMake(s * 100, 0)];
            [path addLineToPoint:CGPointMake(s * 100 + 50, 0)];
            [path addCurveToPoint:CGPointMake(s * 100 + 50, 50) controlPoint1:CGPointMake(s * 100 + 70, 10) controlPoint2:CGPointMake(s * 100 + 70, 40)];
            [path addQuadCurveToPoint:CGPointMake(s * 100, 50) controlPoint:CGPointMake(s * 100 + 25, 70)];
            [path closePath];
        }
        NSInteger elementCount = [path elementCount];
        for (NSInteger i = 0; i < elementCount; i++) {
            [path lengthOfElement:i withAcceptableError:0.5];
            [path changesPositionDuringElement:i];
            [path subpathRangeForElement:i];
        }
        [path length];
        // the flattened path that `path` keeps, not a copy of it: its caches
        // must be freed when `path` releases it
        NS_VALID_UNTIL_END_OF_SCOPE UIBezierPath *flat = [path bezierPathByFlatteningPathAndImmutable:YES];
        XCTAssertEqual(flat, [path bezierPathByFlatteningPathAndImmutable:YES]);
        PBCacheStatistics beforeFlat = [UIBezierPath mmpb_cacheStatistics];
        [flat length];
        PBCacheStatistics afterFlat = [UIBezierPath mmpb_cacheStatistics];
        XCTAssertGreaterThan(afterFlat.liveAllocations, beforeFlat.liveAllocations);
        NS_VALID_UNTIL_END_OF_SCOPE UIBezierPath *copy = [path copy];
        [copy applyTransform:CGAffineTransformMakeTranslation(10, 10)];
        [copy length];

        PBCacheStatistics live = [UIBezierPath mmpb_cacheStatistics];
        XCTAssertGreaterThan(live.liveAllocations, baseline.liveAllocations);
        XCTAssertGreaterThan(live.liveBytes, baseline.liveBytes);
    }

    PBCacheStatistics released = [UIBezierPath mmpb_cacheStatistics];
    XCTAssertEqual(released.liveAllocations, baseline.liveAllocations);
    XCTAssertEqual(released.liveBytes, baseline.liveBytes);
}

- (void)testPublicCopyCGPathElementIsNotCounted
{
    CGPoint point = CGPointMake(1, 2);
    CGPathElement element = {kCGPathElementAddLineToPoint, &point};

    PBCacheStatistics before = [UIBezierPath mmpb_cacheStatistics];
    CGPathElement *copy = [UIBezierPath copyCGPathElement:&element];
    PBCacheStatistics after = [UIBezierPath mmpb_cacheStatistics];

    // the caller owns and frees this copy, so it is not cache memory
    XCTAssertEqual(after.liveAllocations, before.liveAllocations);
    XCTAssertEqual(after.liveBytes, before.liveBytes);

    free(copy->points);
    free(copy);
}

@end
