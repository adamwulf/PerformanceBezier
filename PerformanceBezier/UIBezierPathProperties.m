//
//  UIBezierPathProperties.m
//  PerformanceBezier
//
//  Created by Adam Wulf on 2/1/15.
//  Copyright (c) 2015 Milestone Made, LLC. All rights reserved.
//

#import "UIBezierPathProperties.h"
#import "UIBezierPath+CacheStatistics_Private.h"

// Initial allocation size for the lazy-grown C-array caches below.
// The growth path doubles on overflow, so this only controls the floor
// for paths small enough to never trigger growth.
static const NSInteger kDefaultCacheFloor = 16;

typedef struct LengthCacheItem {
    CGFloat acceptableError;
    CGFloat length;
} LengthCacheItem;

// `knownElementCount` ≤ 0 means "unknown" — falls back to the doubling heuristic.
// Safe even if knownElementCount is stale: the lowerBound floor always guarantees
// room for `index`, and the grow path corrects any undersize on overflow.
static inline NSInteger initialCacheSizeForElementIndex(NSInteger index, NSInteger knownElementCount)
{
    NSInteger lowerBound = MAX(kDefaultCacheFloor, index + 1);
    if (knownElementCount > 0) {
        return MAX(lowerBound, knownElementCount);
    }
    return MAX(lowerBound, (NSInteger)pow(2, log2(index + 1) + 1));
}

@implementation UIBezierPathProperties {
    BOOL isFlat;
    BOOL knowsIfClosed;
    BOOL isClosed;
    BOOL hasLastPoint;
    CGPoint lastPoint;
    BOOL hasFirstPoint;
    CGPoint firstPoint;
    CGFloat tangentAtEnd;
    NSInteger cachedElementCount;
    UIBezierPath *bezierPathByFlatteningPath;
    LengthCacheItem* elementLengthCache;
    LengthCacheItem* totalLengthCache;
    ElementPositionChange* elementPositionChangeCache;
    NSInteger lengthCacheCount;
    NSInteger totalLengthCacheCount;
    NSInteger elementPositionChangeCacheCount;
    NSObject *lock;

    NSRange *subpathRanges;
    NSInteger subpathRangesCount;
    NSInteger subpathRangesNextIndex;
}

@synthesize bounds;
@synthesize isFlat;
@synthesize knowsIfClosed;
@synthesize isClosed;
@synthesize hasLastPoint;
@synthesize lastPoint;
@synthesize tangentAtEnd;
@synthesize cachedElementCount;
@synthesize bezierPathByFlatteningPath;
@synthesize hasFirstPoint;
@synthesize firstPoint;
@synthesize userInfo=_userInfo;

+ (BOOL)supportsSecureCoding
{
    return YES;
}

- (instancetype)init {
    if(self = [super init]){
        elementLengthCache = nil;
        totalLengthCache = nil;
        elementPositionChangeCache = nil;
        lengthCacheCount = 0;
        totalLengthCacheCount = 0;
        elementPositionChangeCacheCount = 0;
        subpathRanges = nil;
        subpathRangesCount = 0;
        subpathRangesNextIndex = 0;
        lock = [[NSObject alloc] init];
        bounds = CGRectNull;
    }
    
    return self;
}

- (id)initWithCoder:(NSCoder *)decoder
{
    self = [super init];
    if (!self) {
        return nil;
    }
    isFlat = [decoder decodeBoolForKey:@"pathProperties_isFlat"];
    knowsIfClosed = [decoder decodeBoolForKey:@"pathProperties_knowsIfClosed"];
    isClosed = [decoder decodeBoolForKey:@"pathProperties_isClosed"];
    hasLastPoint = [decoder decodeBoolForKey:@"pathProperties_hasLastPoint"];
    lastPoint = [decoder decodeCGPointForKey:@"pathProperties_lastPoint"];
    hasFirstPoint = [decoder decodeBoolForKey:@"pathProperties_hasFirstPoint"];
    firstPoint = [decoder decodeCGPointForKey:@"pathProperties_firstPoint"];
    tangentAtEnd = [decoder decodeFloatForKey:@"pathProperties_tangentAtEnd"];
    cachedElementCount = [decoder decodeIntegerForKey:@"pathProperties_cachedElementCount"];
    // the moveTo swizzle reads this with the count. archives made before it was
    // archived decode NO, which is what they always got.
    self.lastAddedElementWasMoveTo = [decoder decodeBoolForKey:@"pathProperties_lastAddedElementWasMoveTo"];
    CGRect val = [decoder decodeCGRectForKey:@"pathProperties_bounds"];
    if (CGRectEqualToRect(val, CGRectNull) || CGRectEqualToRect(val, CGRectZero)) {
        bounds = CGRectNull;
    } else {
        bounds = val;
    }
    lengthCacheCount = 0;
    lock = [[NSObject alloc] init];
    return self;
}

- (void)encodeWithCoder:(NSCoder *)aCoder
{
    [aCoder encodeBool:isFlat forKey:@"pathProperties_isFlat"];
    [aCoder encodeBool:knowsIfClosed forKey:@"pathProperties_knowsIfClosed"];
    [aCoder encodeBool:isClosed forKey:@"pathProperties_isClosed"];
    [aCoder encodeBool:hasLastPoint forKey:@"pathProperties_hasLastPoint"];
    [aCoder encodeCGPoint:lastPoint forKey:@"pathProperties_lastPoint"];
    [aCoder encodeBool:hasFirstPoint forKey:@"pathProperties_hasFirstPoint"];
    [aCoder encodeCGPoint:firstPoint forKey:@"pathProperties_firstPoint"];
    [aCoder encodeFloat:tangentAtEnd forKey:@"pathProperties_tangentAtEnd"];
    [aCoder encodeInteger:cachedElementCount forKey:@"pathProperties_cachedElementCount"];
    [aCoder encodeBool:self.lastAddedElementWasMoveTo forKey:@"pathProperties_lastAddedElementWasMoveTo"];
    [aCoder encodeCGRect:bounds forKey:@"pathProperties_bounds"];
}

- (NSMutableDictionary *)userInfo {
    if (!_userInfo) {
        _userInfo = [[NSMutableDictionary alloc] init];
    }

    return _userInfo;
}

// for some reason the iPad 1 on iOS 5 needs to have this
// method coded and not synthesized.
- (void)setBezierPathByFlatteningPath:(UIBezierPath *)_bezierPathByFlatteningPath
{
    bezierPathByFlatteningPath = _bezierPathByFlatteningPath;
    // The threshold is unknown until the caller records it for the new path.
    _cachedFlatteningThreshold = NAN;
}

- (void)dealloc
{
    @synchronized (lock) {
        if (totalLengthCacheCount > 0 && totalLengthCache){
            MMPBCacheFree(totalLengthCache);
            totalLengthCache = nil;
            totalLengthCacheCount = 0;
        }
        if (lengthCacheCount > 0 && elementLengthCache){
            MMPBCacheFree(elementLengthCache);
            elementLengthCache = nil;
            lengthCacheCount = 0;
        }
        if (elementPositionChangeCacheCount > 0 && elementPositionChangeCache){
            MMPBCacheFree(elementPositionChangeCache);
            elementPositionChangeCache = nil;
            elementPositionChangeCacheCount = 0;
        }
        if (subpathRangesCount > 0 && subpathRanges){
            MMPBCacheFree(subpathRanges);
            subpathRanges = nil;
            subpathRangesCount = 0;
            subpathRangesNextIndex = 0;
        }
    }

    bezierPathByFlatteningPath = nil;

    _userInfo = nil;

    lock = nil;
}

// Both caches belong to this class. Copy their state without dispatching
// individual getters and setters for every field on each append.
- (void)prepareForAppendingProperties:(UIBezierPathProperties *)other toEmptyPath:(BOOL)wasEmpty
{
    if (!other) {
        return;
    }
    [self resetSubpathRangeCount];
    bounds = CGRectNull;
    _lastAddedElementWasMoveTo = NO;
    bezierPathByFlatteningPath = nil;
    isFlat = (wasEmpty || isFlat) && other->isFlat;
    if (wasEmpty) {
        hasFirstPoint = NO;
    }

    // A single closed subpath makes the whole path closed. An unknown
    // suffix can invalidate a known open result, but never a closed one.
    if (other->knowsIfClosed) {
        if (other->isClosed) {
            isClosed = YES;
            knowsIfClosed = YES;
        }
    } else if (!isClosed) {
        knowsIfClosed = NO;
    }

    hasLastPoint = other->hasLastPoint;
    lastPoint = other->lastPoint;
    tangentAtEnd = other->tangentAtEnd;
    cachedElementCount = 0;
}

#pragma mark - Element Length Cache

/// Returns -1 if we do not have cached information for this element that matches the input acceptableError
-(CGFloat)cachedLengthForElementIndex:(NSInteger)index acceptableError:(CGFloat)error{
    @synchronized (lock) {
        if (index < 0 || index >= lengthCacheCount){
            return -1;
        }
    
        if (elementLengthCache[index].acceptableError == error){
            return elementLengthCache[index].length;
        }
    }
    
    return -1;
}

-(void)cacheLength:(CGFloat)length forElementIndex:(NSInteger)index acceptableError:(CGFloat)error{
    @synchronized (lock) {
        if (lengthCacheCount == 0){
            const NSInteger DefaultCount = initialCacheSizeForElementIndex(index, cachedElementCount);
            elementLengthCache = MMPBCacheCalloc(DefaultCount, sizeof(LengthCacheItem));
            lengthCacheCount = DefaultCount;
        } else if (index >= lengthCacheCount) {
            // increase our cache size
            LengthCacheItem* oldCache = elementLengthCache;
            NSInteger oldLength = lengthCacheCount;
            const NSInteger IdealCount = pow(2, log2(index + 1) + 1);
            lengthCacheCount = MAX(lengthCacheCount * 2, IdealCount);
            elementLengthCache = MMPBCacheCalloc(lengthCacheCount, sizeof(LengthCacheItem));
            memcpy(elementLengthCache, oldCache, oldLength * sizeof(LengthCacheItem));
            MMPBCacheFree(oldCache);
        }

        elementLengthCache[index].length = length;
        elementLengthCache[index].acceptableError = error;
    }
}

#pragma mark - Total Length Cache

/// Returns -1 if we do not have cached information for this element that matches the input acceptableError
-(CGFloat)cachedLengthOfPathThroughElementIndex:(NSInteger)index acceptableError:(CGFloat)error {
    @synchronized (lock) {
        if (index < 0 || index >= totalLengthCacheCount){
            return -1;
        }

        if (totalLengthCache[index].acceptableError == error){
            return totalLengthCache[index].length;
        }
    }

    return -1;
}

-(void)cacheLengthOfPath:(CGFloat)length throughElementIndex:(NSInteger)index acceptableError:(CGFloat)error {
    @synchronized (lock) {
        if (totalLengthCacheCount == 0){
            const NSInteger DefaultCount = initialCacheSizeForElementIndex(index, cachedElementCount);
            totalLengthCache = MMPBCacheCalloc(DefaultCount, sizeof(LengthCacheItem));
            totalLengthCacheCount = DefaultCount;
        } else if (index >= totalLengthCacheCount) {
            // increase our cache size
            LengthCacheItem* oldCache = totalLengthCache;
            NSInteger oldLength = totalLengthCacheCount;
            const NSInteger IdealCount = pow(2, log2(index + 1) + 1);
            totalLengthCacheCount = MAX(totalLengthCacheCount * 2, IdealCount);
            totalLengthCache = MMPBCacheCalloc(totalLengthCacheCount, sizeof(LengthCacheItem));
            memcpy(totalLengthCache, oldCache, oldLength * sizeof(LengthCacheItem));
            MMPBCacheFree(oldCache);
        }

        totalLengthCache[index].length = length;
        totalLengthCache[index].acceptableError = error;
    }
}

#pragma mark - Cached Element Position Changes

-(void)cacheElementIndex:(NSInteger)index changesPosition:(BOOL)changesPosition{
    @synchronized (lock) {
        if (elementPositionChangeCacheCount == 0){
            const NSInteger DefaultCount = initialCacheSizeForElementIndex(index, cachedElementCount);
            elementPositionChangeCache = MMPBCacheCalloc(DefaultCount, sizeof(ElementPositionChange));
            elementPositionChangeCacheCount = DefaultCount;
        } else if (index >= elementPositionChangeCacheCount) {
            // increase our cache size
            ElementPositionChange* oldCache = elementPositionChangeCache;
            NSInteger oldLength = elementPositionChangeCacheCount;
            const NSInteger IdealCount = pow(2, log2(index + 1) + 1);
            elementPositionChangeCacheCount = MAX(elementPositionChangeCacheCount * 2, IdealCount);
            elementPositionChangeCache = MMPBCacheCalloc(elementPositionChangeCacheCount, sizeof(ElementPositionChange));
            memcpy(elementPositionChangeCache, oldCache, oldLength * sizeof(ElementPositionChange));
            MMPBCacheFree(oldCache);
        }

        elementPositionChangeCache[index] = changesPosition ? kPositionChangeYes : kPositionChangeNo;
    }
}

-(ElementPositionChange)cachedElementIndexDoesChangePosition:(NSInteger)index {
    @synchronized (lock) {
        if (index < 0 || index >= elementPositionChangeCacheCount){
            return kPositionChangeUnknown;
        }

        return elementPositionChangeCache[index];
    }
}

#pragma mark - Subpath Ranges

// Track subpath ranges of this path. whenever an element is added to this path
// this method should be called to clear the subpath cache count
-(void)resetSubpathRangeCount {
    @synchronized (lock) {
        if (subpathRangesNextIndex > 0 && subpathRangesCount > 0) {
            subpathRangesNextIndex = 0;
        }
    }
}

-(void)cacheSubpathRange:(NSRange)range {
    @synchronized (lock) {
        if (subpathRangesCount == 0){
            const NSInteger DefaultCount = kDefaultCacheFloor;
            subpathRanges = MMPBCacheCalloc(DefaultCount, sizeof(NSRange));
            subpathRangesCount = DefaultCount;
        } else if (subpathRangesNextIndex >= subpathRangesCount) {
            // increase our cache size
            NSRange* oldCache = subpathRanges;
            NSInteger oldLength = subpathRangesCount;
            const NSInteger IdealCount = pow(2, log2(subpathRangesNextIndex + 1) + 1);
            subpathRangesCount = MAX(subpathRangesCount * 2, IdealCount);
            subpathRanges = MMPBCacheCalloc(subpathRangesCount, sizeof(NSRange));
            memcpy(subpathRanges, oldCache, oldLength * sizeof(NSRange));
            MMPBCacheFree(oldCache);
        }

        subpathRanges[subpathRangesNextIndex] = range;
        subpathRangesNextIndex ++;
    }
}

-(NSRange)subpathRangeForElementIndex:(NSInteger)elementIndex {
    @synchronized (lock) {
        for (NSInteger i=0; i < subpathRangesNextIndex && i < subpathRangesCount; i++) {
            NSRange rng = subpathRanges[i];
            if (rng.length == 0) {
                break;
            }
            if (NSLocationInRange(elementIndex, rng)) {
                return rng;
            }
        }
    }
    return NSMakeRange(NSNotFound, 0);
}

#pragma mark - Reset

-(void)resetElementCaches {
    @synchronized (lock) {
        if (lengthCacheCount > 0 && elementLengthCache) {
            MMPBCacheFree(elementLengthCache);
            elementLengthCache = nil;
            lengthCacheCount = 0;
        }
        if (totalLengthCacheCount > 0 && totalLengthCache) {
            MMPBCacheFree(totalLengthCache);
            totalLengthCache = nil;
            totalLengthCacheCount = 0;
        }
        if (elementPositionChangeCacheCount > 0 && elementPositionChangeCache) {
            MMPBCacheFree(elementPositionChangeCache);
            elementPositionChangeCache = nil;
            elementPositionChangeCacheCount = 0;
        }
    }
}

@end
