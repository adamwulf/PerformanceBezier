# Path cache timing and memory

The first element count on a 1,000-element path took **29% less time** after
the six changes. Assigning an empty CGPath became more expensive, but it
released the old element caches immediately. The median time for assignment
and teardown together changed little.[^1]

| Median per operation | Before `6755241` | After `9478846` |
| --- | ---: | ---: |
| Import CGPath and store in array | 62.86 µs | 60.83 µs |
| First element count | 195.72 µs | 138.45 µs |
| Cached element count | 22.45 ns | 24.05 ns |
| Read cache statistics | 1.90 ns | 5.00 ns |
| Assign empty CGPath | 1.07 µs | 53.34 µs |
| Release paths and drain pool | 67.26 µs | 11.93 µs |
| Assignment plus teardown | 68.75 µs | 65.44 µs |

| Live cache storage across 32 paths | Before | After |
| --- | ---: | ---: |
| After first counts | 1,024,000 bytes in 64,000 blocks | 1,024,000 bytes in 64,000 blocks |
| After assignment, paths still alive | 1,024,000 bytes in 64,000 blocks | 0 bytes |
| After releasing paths | 0 bytes | 0 bytes |

These are deltas from the start of each trial. The test checks that releasing
the paths returns both counters to baseline. Only tracked cache blocks count.
The numbers exclude Objective-C objects, UIKit storage and other process memory.[^2][^3]

## Repeat the comparison

Use identical copies of `PerformanceBezierTests/PerformanceBezierCPUTest.m`
in both builds. The historical revisions predate this benchmark. Run on the
same simulator with parallel testing disabled and a separate DerivedData
directory for each revision. Set `SIMULATOR_ID` to an available simulator's
UDID. This run used an iPhone 18 Pro simulator on iOS 27.2 with a command-line
deployment target override.

```sh
xcodebuild -project PerformanceBezier.xcodeproj -scheme PerformanceBezier \
    -configuration Release -destination "platform=iOS Simulator,id=$SIMULATOR_ID" \
    -derivedDataPath ./DerivedData/benchmark -parallel-testing-enabled NO \
    -only-testing:PerformanceBezierTests/PerformanceBezierCPUTest/testCacheTimingAndMemory \
    IPHONEOS_DEPLOYMENT_TARGET=15.0 test
```

Each launch discards one warmup and prints seven `PBBench` rows. Each row
times a batch of 32 paths sharing one source CGPath, then 200,000 cached reads
on one path and 200,000 single-threaded statistics reads. Times are normalized
per path or read. Each path has one move and 999 lines.[^2]

We used four launches per revision in the order ABBA BAAB (A is the
baseline). Take the median of the 28 observations per revision for each
column. For combined cleanup, add `clear_ns` and `drain_ns` in each row
before taking the median. Small changes can reflect simulator noise.
The comparison measures all six changes together and does not isolate the
cost of individual commits or lock contention.[^1]

[^1]: [Release simulator samples, 2026-12-17](cache-benchmark.csv)
[^2]: [XCTest workload and release assertions](../PerformanceBezierTests/PerformanceBezierCPUTest.m:PerformanceBezierCPUTest.testCacheTimingAndMemory)
[^3]: [Definition of tracked cache memory](../PerformanceBezier/UIBezierPath+CacheStatistics.h:PBCacheStatistics)
