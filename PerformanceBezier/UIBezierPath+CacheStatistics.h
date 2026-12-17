//
//  UIBezierPath+CacheStatistics.h
//  PerformanceBezier
//
//  Created by Adam Wulf on 12/17/26.
//  Copyright © 2026 Milestone Made. All rights reserved.
//

#import <UIKit/UIKit.h>

/// Process-wide totals for the memory that PerformanceBezier's per-path caches hold.
///
/// Counted: the element-indexed length, total-length, position-change and subpath-range
/// caches of every path, and the copied elements behind -elementAtIndex:. Not counted:
/// the Objective-C objects that hold them, and flattened copies of paths (those are
/// paths too, so their own caches are counted).
typedef struct PBCacheStatistics {
    /// Bytes held by live cache blocks, as malloc_size reports them.
    NSUInteger liveBytes;
    /// Number of live cache blocks.
    NSUInteger liveAllocations;
} PBCacheStatistics;

@interface UIBezierPath (CacheStatistics)

/// Returns the current totals for all paths in the process. Safe to call from any thread.
/// The fields are two independent atomic counters, read one after the other. While other
/// threads allocate or free cache memory, each can reflect a different stage of that work.
+ (PBCacheStatistics)mmpb_cacheStatistics;

@end
