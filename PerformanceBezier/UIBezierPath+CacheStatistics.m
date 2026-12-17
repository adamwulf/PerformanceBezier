//
//  UIBezierPath+CacheStatistics.m
//  PerformanceBezier
//
//  Created by Adam Wulf on 12/17/26.
//  Copyright © 2026 Milestone Made. All rights reserved.
//

#import "UIBezierPath+CacheStatistics.h"
#import "UIBezierPath+CacheStatistics_Private.h"
#import <malloc/malloc.h>
#import <stdatomic.h>

// Relaxed ordering: these are independent totals for telemetry, and no other
// memory is published through them.
static _Atomic(NSUInteger) sLiveBytes = 0;
static _Atomic(NSUInteger) sLiveAllocations = 0;

void MMPBCacheStatisticsAddBlock(const void *ptr)
{
    if (!ptr) {
        return;
    }
    atomic_fetch_add_explicit(&sLiveBytes, malloc_size(ptr), memory_order_relaxed);
    atomic_fetch_add_explicit(&sLiveAllocations, 1, memory_order_relaxed);
}

void *MMPBCacheCalloc(size_t count, size_t size)
{
    void *ptr = calloc(count, size);
    MMPBCacheStatisticsAddBlock(ptr);
    return ptr;
}

void MMPBCacheFree(void *ptr)
{
    if (!ptr) {
        return;
    }
    atomic_fetch_sub_explicit(&sLiveBytes, malloc_size(ptr), memory_order_relaxed);
    atomic_fetch_sub_explicit(&sLiveAllocations, 1, memory_order_relaxed);
    free(ptr);
}

@implementation UIBezierPath (CacheStatistics)

+ (PBCacheStatistics)mmpb_cacheStatistics
{
    PBCacheStatistics stats;
    stats.liveBytes = atomic_load_explicit(&sLiveBytes, memory_order_relaxed);
    stats.liveAllocations = atomic_load_explicit(&sLiveAllocations, memory_order_relaxed);
    return stats;
}

@end
