//
//  UIBezierPath+CacheStatistics_Private.h
//  PerformanceBezier
//
//  Created by Adam Wulf on 12/17/26.
//  Copyright © 2026 Milestone Made. All rights reserved.
//

#import <Foundation/Foundation.h>

/// Adds a block that a cache now owns to +mmpb_cacheStatistics. Ignores NULL.
void MMPBCacheStatisticsAddBlock(const void *ptr);

/// calloc() for cache memory: the block is added to +mmpb_cacheStatistics.
void *MMPBCacheCalloc(size_t count, size_t size);

/// free() for cache memory: the block is removed from +mmpb_cacheStatistics
/// before it is freed. Ignores NULL. Only pass blocks from MMPBCacheCalloc
/// or MMPBCacheStatisticsAddBlock.
void MMPBCacheFree(void *ptr);
