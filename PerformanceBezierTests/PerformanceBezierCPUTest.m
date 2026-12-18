//
//  PerformanceBezierCPUTest.m
//  PerformanceBezierTests
//
//  Created by Adam Wulf on 2/26/21.
//  Copyright © 2021 Milestone Made. All rights reserved.
//

#import <XCTest/XCTest.h>
#import <time.h>
#import "PerformanceBezierAbstractTest.h"

@interface PerformanceBezierCPUTest : PerformanceBezierAbstractTest

@end

@implementation PerformanceBezierCPUTest

// Keep this workload deterministic so the same test can run against two revisions.
// Exercise a cold count by importing geometry instead of adding elements through
// UIBezierPath, which maintains its count incrementally.
- (void)testCacheTimingAndMemory
{
    const NSInteger elements = 1000;
    const NSInteger batch = 32;
    const NSInteger reads = 200000;
    CGMutablePathRef source = CGPathCreateMutable();
    CGPathMoveToPoint(source, NULL, 0, 0);
    for (NSInteger i = 1; i < elements; i++) {
        CGPathAddLineToPoint(source, NULL, i, i % 7);
    }
    CGPathRef geometry = CGPathCreateCopy(source);
    CGPathRelease(source);
    CGPathRef empty = CGPathCreateMutable();

    // Discard one warmup. Report observations without machine-specific thresholds.
    for (NSInteger trial = 0; trial <= 7; trial++) {
        PBCacheStatistics baseline = [UIBezierPath mmpb_cacheStatistics];
        PBCacheStatistics live, replaced;
        uint64_t start, imported, counted, warmStart, warmEnd, snapshots, clearStart, cleared, drainStart;
        @autoreleasepool {
            NS_VALID_UNTIL_END_OF_SCOPE NSMutableArray<UIBezierPath *> *paths = [NSMutableArray arrayWithCapacity:batch];
            start = clock_gettime_nsec_np(CLOCK_UPTIME_RAW);
            for (NSInteger i = 0; i < batch; i++) {
                [paths addObject:[UIBezierPath bezierPathWithCGPath:geometry]];
            }
            imported = clock_gettime_nsec_np(CLOCK_UPTIME_RAW);
            NSInteger total = 0;
            for (UIBezierPath *path in paths) {
                total += path.elementCount;
            }
            counted = clock_gettime_nsec_np(CLOCK_UPTIME_RAW);
            XCTAssertEqual(total, batch * elements);
            live = [UIBezierPath mmpb_cacheStatistics];
            XCTAssertGreaterThan(live.liveBytes, baseline.liveBytes);
            XCTAssertGreaterThan(live.liveAllocations, baseline.liveAllocations);

            UIBezierPath *first = paths.firstObject;
            NSInteger hits = 0;
            warmStart = clock_gettime_nsec_np(CLOCK_UPTIME_RAW);
            for (NSInteger i = 0; i < reads; i++) {
                hits += first.elementCount;
            }
            warmEnd = clock_gettime_nsec_np(CLOCK_UPTIME_RAW);
            NSUInteger blocks = 0;
            for (NSInteger i = 0; i < reads; i++) {
                blocks += [UIBezierPath mmpb_cacheStatistics].liveAllocations;
            }
            snapshots = clock_gettime_nsec_np(CLOCK_UPTIME_RAW);
            XCTAssertEqual(hits, reads * elements);
            XCTAssertEqual(blocks, reads * live.liveAllocations);

            clearStart = clock_gettime_nsec_np(CLOCK_UPTIME_RAW);
            for (UIBezierPath *path in paths) {
                path.CGPath = empty;
            }
            cleared = clock_gettime_nsec_np(CLOCK_UPTIME_RAW);
            replaced = [UIBezierPath mmpb_cacheStatistics];
            // Older setters defer freeing the element cache until the paths die.
            drainStart = clock_gettime_nsec_np(CLOCK_UPTIME_RAW);
        }
        uint64_t drained = clock_gettime_nsec_np(CLOCK_UPTIME_RAW);
        PBCacheStatistics released = [UIBezierPath mmpb_cacheStatistics];
        XCTAssertEqual(released.liveBytes, baseline.liveBytes);
        XCTAssertEqual(released.liveAllocations, baseline.liveAllocations);
        if (trial) {
            NSLog(@"PBBench trial=%ld import_ns=%.1f cold_count_ns=%.1f warm_count_ns=%.1f snapshot_ns=%.1f clear_ns=%.1f drain_ns=%.1f live_bytes=%ld live_blocks=%ld cleared_bytes=%ld cleared_blocks=%ld",
                  (long)trial, (imported - start) / (double)batch, (counted - imported) / (double)batch,
                  (warmEnd - warmStart) / (double)reads, (snapshots - warmEnd) / (double)reads,
                  (cleared - clearStart) / (double)batch, (drained - drainStart) / (double)batch,
                  (long)live.liveBytes - (long)baseline.liveBytes, (long)live.liveAllocations - (long)baseline.liveAllocations,
                  (long)replaced.liveBytes - (long)baseline.liveBytes, (long)replaced.liveAllocations - (long)baseline.liveAllocations);
        }
    }
    CGPathRelease(empty);
    CGPathRelease(geometry);
}

// Prepare each receiver once per trial so the operation under test always
// sees the same cache state. Keep preparation and validation outside timing.
- (void)testPathMutationTiming
{
    const NSInteger batch = 4096;
    UIBezierPath *empty = [UIBezierPath bezierPath];
    UIBezierPath *rect = [UIBezierPath bezierPathWithRect:CGRectMake(1, 2, 3, 4)];
    UIBezierPath *line = [UIBezierPath bezierPath];
    [line moveToPoint:CGPointMake(10, 20)];
    [line addLineToPoint:CGPointMake(100, 100)];

    for (NSInteger trial = 0; trial <= 7; trial++) {
        @autoreleasepool {
            NSMutableArray<UIBezierPath *> *lines = [NSMutableArray arrayWithCapacity:batch];
            NSMutableArray<UIBezierPath *> *receivers = [NSMutableArray arrayWithCapacity:batch];
            for (NSInteger i = 0; i < batch; i++) {
                [lines addObject:[UIBezierPath bezierPathWithCGPath:line.CGPath]];
                UIBezierPath *receiver = [UIBezierPath bezierPath];
                XCTAssertFalse(receiver.isClosed);
                [receivers addObject:receiver];
            }

            uint64_t start = clock_gettime_nsec_np(CLOCK_UPTIME_RAW);
            for (UIBezierPath *path in lines) {
                [path addLineToPoint:CGPointMake(100, 200)];
            }
            uint64_t added = clock_gettime_nsec_np(CLOCK_UPTIME_RAW);
            for (UIBezierPath *path in lines) {
                [path appendPath:empty];
            }
            uint64_t appendedEmpty = clock_gettime_nsec_np(CLOCK_UPTIME_RAW);
            for (UIBezierPath *path in receivers) {
                [path appendPath:rect];
            }
            uint64_t appendedClosed = clock_gettime_nsec_np(CLOCK_UPTIME_RAW);

            // Compare UIKit geometry on both revisions. The regression tests
            // separately check the cached values that were wrong before the fixes.
            XCTAssertTrue(CGPointEqualToPoint(lines.lastObject.currentPoint, CGPointMake(100, 200)));
            XCTAssertTrue(CGPathEqualToPath(receivers.lastObject.CGPath, rect.CGPath));
            if (trial) {
                NSLog(@"PBMutation trial=%ld line_ns=%.1f append_empty_ns=%.1f append_closed_ns=%.1f",
                      (long)trial, (added - start) / (double)batch, (appendedEmpty - added) / (double)batch,
                      (appendedClosed - appendedEmpty) / (double)batch);
            }
        }
    }
}

// Each block runs once per path, so the inner loop calls UIKit directly.
- (void)benchmarkDrawing:(NSString *)kind draw:(void (^)(UIBezierPath *, NSInteger))draw
{
    const NSInteger batch = 64;
    const NSInteger segments = 512;
    const NSInteger chunk = 16;
    const NSInteger appends = segments / chunk;
    UIBezierPath *suffix = [UIBezierPath bezierPath];
    [suffix moveToPoint:CGPointZero];
    draw(suffix, chunk);

    for (NSInteger trial = 0; trial <= 7; trial++) {
        @autoreleasepool {
            NSMutableArray<UIBezierPath *> *paths = [NSMutableArray arrayWithCapacity:batch];
            NSMutableArray<UIBezierPath *> *receivers = [NSMutableArray arrayWithCapacity:batch];
            for (NSInteger i = 0; i < batch; i++) {
                UIBezierPath *path = [UIBezierPath bezierPath];
                [path moveToPoint:CGPointZero];
                [paths addObject:path];
                UIBezierPath *receiver = [UIBezierPath bezierPath];
                [receiver moveToPoint:CGPointZero];
                draw(receiver, chunk);
                [receivers addObject:receiver];
            }

            PBCacheStatistics baseline = [UIBezierPath mmpb_cacheStatistics];
            uint64_t start = clock_gettime_nsec_np(CLOCK_UPTIME_RAW);
            for (UIBezierPath *path in paths) {
                draw(path, segments);
            }
            uint64_t drawn = clock_gettime_nsec_np(CLOCK_UPTIME_RAW);
            for (UIBezierPath *receiver in receivers) {
                for (NSInteger i = 0; i < appends; i++) {
                    [receiver appendPath:suffix];
                }
            }
            uint64_t appended = clock_gettime_nsec_np(CLOCK_UPTIME_RAW);
            PBCacheStatistics live = [UIBezierPath mmpb_cacheStatistics];

            // A cold elementCount after append can populate the element cache.
            // Validate only after both the timer and the memory snapshot.
            XCTAssertEqual(paths.lastObject.elementCount, segments + 1);
            XCTAssertEqual(receivers.lastObject.elementCount, (appends + 1) * (chunk + 1));
            XCTAssertTrue(CGPointEqualToPoint(paths.lastObject.currentPoint, CGPointMake(segments, segments % 7)));
            XCTAssertTrue(CGPointEqualToPoint(receivers.lastObject.currentPoint, suffix.currentPoint));
            if (trial) {
                NSLog(@"PBDrawing kind=%@ trial=%ld segment_ns=%.2f append_ns=%.2f cache_bytes=%ld cache_blocks=%ld",
                      kind, (long)trial, (drawn - start) / (double)(batch * segments), (appended - drawn) / (double)(batch * appends),
                      (long)live.liveBytes - (long)baseline.liveBytes, (long)live.liveAllocations - (long)baseline.liveAllocations);
            }
        }
    }
}

- (void)testDrawingTiming
{
    [self benchmarkDrawing:@"line" draw:^(UIBezierPath *path, NSInteger count) {
        for (NSInteger i = 1; i <= count; i++) {
            [path addLineToPoint:CGPointMake(i, i % 7)];
        }
    }];
    [self benchmarkDrawing:@"quadratic" draw:^(UIBezierPath *path, NSInteger count) {
        for (NSInteger i = 1; i <= count; i++) {
            [path addQuadCurveToPoint:CGPointMake(i, i % 7) controlPoint:CGPointMake(i - 0.5, i % 7 + 2)];
        }
    }];
    [self benchmarkDrawing:@"cubic" draw:^(UIBezierPath *path, NSInteger count) {
        for (NSInteger i = 1; i <= count; i++) {
            [path addCurveToPoint:CGPointMake(i, i % 7) controlPoint1:CGPointMake(i - 0.75, i % 7 - 2) controlPoint2:CGPointMake(i - 0.25, i % 7 + 2)];
        }
    }];
}

- (CGPoint) randomPointNear:(CGPoint)otherPoint {
    return [self randomPointNear:otherPoint close:YES];
}

- (CGPoint) randomPointNear:(CGPoint)otherPoint close:(BOOL)close {
    NSInteger delta = close ? 4 : 10;
    // + or - 4 or 10pts with 2 significant fractional digits
    return CGPointMake(otherPoint.x + rand() % (delta * 2 * 100) / 100.0 - 10, otherPoint.y + rand() % 2000 / 100.0 - 10);
}

- (UIBezierPath *)generateRandomPath {
    UIBezierPath *path = [UIBezierPath bezierPath];
    [path moveToPoint:CGPointZero];

    while ([path elementCount] < 10000) {
        CGPoint dest = [self randomPointNear:[path lastPoint] close:NO];
        [path addCurveToPoint:dest controlPoint1:[self randomPointNear:[path lastPoint]] controlPoint2:[self randomPointNear:dest]];
    }

    return path;
}

- (UIBezierPath *)generateRandomPathWithSubpaths {
    UIBezierPath *path = [UIBezierPath bezierPath];
    [path moveToPoint:CGPointZero];

    while ([path elementCount] < 10000) {
        CGPoint dest = [self randomPointNear:[path lastPoint] close:NO];
        if (rand() % 50 == 0) {
            [path moveToPoint:dest];
        } else {
            [path addCurveToPoint:dest controlPoint1:[self randomPointNear:[path lastPoint]] controlPoint2:[self randomPointNear:dest]];
        }
    }

    return path;
}

- (void)testTotalLengthCache {
    // This is an example of a performance test case.
    [self measureBlock:^{
        for (NSInteger i=0; i<10; i++) {
            // Put the code you want to measure the time of here.
            UIBezierPath *path = [self generateRandomPath];

            for (NSInteger i=0; i<[path elementCount]; i++) {
                [path lengthOfPathThroughElement:i withAcceptableError:0.5];
            }
        }
    }];
}

- (void)testElementLengthCache {
    // This is an example of a performance test case.
    [self measureBlock:^{
        for (NSInteger i=0; i<10; i++) {
            // Put the code you want to measure the time of here.
            UIBezierPath *path = [self generateRandomPath];

            for (NSInteger i=0; i<[path elementCount]; i++) {
                [path lengthOfElement:i withAcceptableError:0.5];
            }
        }
    }];
}

- (void)testSubrangeLengthCache {
    // This is an example of a performance test case.
    [self measureBlock:^{
        for (NSInteger i=0; i<10; i++) {
            // Put the code you want to measure the time of here.
            UIBezierPath *path = [self generateRandomPath];

            for (NSInteger i=0; i<[path elementCount] - 1; i++) {
                [path subpathRangeForElement:i];
            }
        }
    }];
}

@end
