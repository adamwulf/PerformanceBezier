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
/// Counted, one block each: a path's length, total-length, position-change and
/// subpath-range caches, once each has been used. Also counted: the copied elements
/// behind -elementAtIndex:, one block per element plus a second block for its points
/// (every element type except close has points).
///
/// Not counted: UIKit's own storage for the path, the Objective-C objects that hold the
/// caches, and element copies a caller owns, such as the result of +copyCGPathElement:.
/// A cached flattened path is itself a path, so its own caches are counted.
typedef struct PBCacheStatistics {
    /// Bytes held by live cache blocks, as malloc_size reports them.
    NSUInteger liveBytes;
    /// Number of live cache blocks.
    NSUInteger liveAllocations;
} PBCacheStatistics;

@interface UIBezierPath (CacheStatistics)

/// Returns a consistent snapshot for all paths in the process. Safe to call from any thread.
/// Both fields describe the same set of cache blocks, even as other threads allocate or free them.
+ (PBCacheStatistics)mmpb_cacheStatistics;

@end
