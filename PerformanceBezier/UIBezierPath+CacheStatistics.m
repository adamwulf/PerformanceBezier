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
#import <os/lock.h>

static os_unfair_lock sStatisticsLock = OS_UNFAIR_LOCK_INIT;
static PBCacheStatistics sStatistics;

void MMPBCacheStatisticsAddBlock(const void *ptr)
{
    if (!ptr) {
        return;
    }
    size_t size = malloc_size(ptr);
    os_unfair_lock_lock(&sStatisticsLock);
    sStatistics.liveBytes += size;
    sStatistics.liveAllocations++;
    os_unfair_lock_unlock(&sStatisticsLock);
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
    size_t size = malloc_size(ptr);
    os_unfair_lock_lock(&sStatisticsLock);
    sStatistics.liveBytes -= size;
    sStatistics.liveAllocations--;
    os_unfair_lock_unlock(&sStatisticsLock);
    free(ptr);
}

@implementation UIBezierPath (CacheStatistics)

+ (PBCacheStatistics)mmpb_cacheStatistics
{
    os_unfair_lock_lock(&sStatisticsLock);
    PBCacheStatistics stats = sStatistics;
    os_unfair_lock_unlock(&sStatisticsLock);
    return stats;
}

@end
