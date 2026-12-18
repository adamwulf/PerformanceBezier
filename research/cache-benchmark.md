# Path cache timing and memory

The first element count on a 1,000-element path took **30% less time** after
the six changes. Assigning an empty CGPath became more expensive, but it
released the old element caches immediately. The median time for assignment
and teardown together changed little.[^1]

| Median per operation | Before `6755241` | After `9478846` |
| --- | ---: | ---: |
| Import CGPath and store in array | 58.40 µs | 59.11 µs |
| First element count | 185.73 µs | 130.17 µs |
| Cached element count | 21.20 ns | 22.30 ns |
| Read cache statistics | 1.70 ns | 5.00 ns |
| Assign empty CGPath | 0.76 µs | 51.07 µs |
| Release paths and drain pool | 61.25 µs | 11.13 µs |
| Assignment plus teardown | 61.98 µs | 62.33 µs |
| Add line with uncached endpoint | 70.05 ns | 75.50 ns |
| Append empty path to line | 94.30 ns | 10.70 ns |
| Append rectangle to empty path | 95.90 ns | 120.50 ns |

| Live cache storage across 32 paths | Before | After |
| --- | ---: | ---: |
| After first counts | 1,024,000 bytes in 64,000 blocks | 1,024,000 bytes in 64,000 blocks |
| After assignment, paths still alive | 1,024,000 bytes in 64,000 blocks | 0 bytes |
| After releasing paths | 0 bytes | 0 bytes |

These are deltas from the start of each trial. The test checks that releasing
the paths returns both counters to baseline. Only tracked cache blocks count.
The numbers exclude Objective-C objects, UIKit storage and other process memory.[^2][^3]

## Drawing and joining populated paths

Adding individual segments to a growing path changed by less than 7% in
either direction. Joining populated paths with `appendPath:` took about 9%
longer for lines and quadratics. In both cases the newer build had a higher
median in seven of eight consecutive before/after launch pairs.[^4]

| Median time per call | Before `6755241` | After `9478846` | Change |
| --- | ---: | ---: | ---: |
| Add a line | 75.60 ns | 79.33 ns | +4.9% |
| Add a quadratic | 78.28 ns | 79.73 ns | +1.9% |
| Add a cubic | 87.22 ns | 81.16 ns | −6.9% |
| Append 16 lines | 197.80 ns | 216.38 ns | +9.4% |
| Append 16 quadratics | 315.99 ns | 343.78 ns | +8.8% |
| Append 16 cubics | 509.56 ns | 513.02 ns | +0.7% |

Each direct drawing trial starts 64 paths with a move and adds 512 segments
of one kind to each. The separate join trial starts 64 paths with 16 segments
each and appends a prebuilt path of the same kind 32 times per receiver.
Each append includes the source's initial move. Input preparation and
validation are outside the timers.[^5]

Both revisions showed zero net change in tracked cache bytes and blocks
across the two loops before validation. This excludes UIKit's own storage
and cannot detect temporary allocations freed during the loops.[^3][^4]

## Repeat the comparison

Use identical copies of `PerformanceBezierTests/PerformanceBezierCPUTest.m`
in both builds. The historical revisions predate this benchmark. Run on the
same simulator with parallel testing disabled and a separate DerivedData
directory for each revision. Set `SIMULATOR_ID` to an available simulator's
UDID. This run used a MacBook Pro (Mac17,8) on macOS 27.3, Xcode 27.2
(27B52), and an arm64 iPhone 18 Pro simulator on iOS 27.2 with a command-line
deployment target override.

```sh
xcodebuild -project PerformanceBezier.xcodeproj -scheme PerformanceBezier \
    -configuration Release -destination "platform=iOS Simulator,id=$SIMULATOR_ID" \
    -derivedDataPath ./DerivedData/benchmark -parallel-testing-enabled NO \
    -only-testing:PerformanceBezierTests/PerformanceBezierCPUTest/testCacheTimingAndMemory \
    -only-testing:PerformanceBezierTests/PerformanceBezierCPUTest/testPathMutationTiming \
    IPHONEOS_DEPLOYMENT_TARGET=15.0 test
```

Each test discards one warmup and prints seven rows per launch. Each `PBBench` row
times a batch of 32 paths sharing one source CGPath, then 200,000 cached reads
on one path and 200,000 single-threaded statistics reads. Times are normalized
per path or read. Each path has one move and 999 lines.[^2]

Each `PBMutation` row times 4,096 additions to imported lines with uncached
endpoints, then appends an empty path to each result. It also times appending
a rectangle to 4,096 empty paths after reading their closure state. Setup and
geometry checks are outside the timed loops.[^6]

We used four launches per revision in the order ABBA BAAB (A is the
baseline). Take the median of the 28 observations per revision for each
column. The CSV pairs the two tests by launch and trial. For combined
cleanup, add `clear_ns` and `drain_ns` in each row
before taking the median. Small changes can reflect simulator noise.
The comparison measures all six changes together and does not isolate the
cost of individual commits or lock contention.[^1]

For the drawing comparison, replace both test selectors above with
`-only-testing:PerformanceBezierTests/PerformanceBezierCPUTest/testDrawingTiming`.
We used eight launches per revision in the order ABBA BAAB BAAB ABBA.
Each launch recorded seven `PBDrawing` trials per segment kind after one
warmup per kind. The drawing CSV groups the three kinds by launch and trial.
The table uses the median of all 56 observations per revision per column,
with percentages calculated before rounding. The first launch was slower
than subsequent runs and is included.[^4][^5]

[^1]: [Release simulator samples, 2026-12-17](cache-benchmark.csv)
[^2]: [XCTest workload and release assertions](../PerformanceBezierTests/PerformanceBezierCPUTest.m:PerformanceBezierCPUTest.testCacheTimingAndMemory)
[^3]: [Definition of tracked cache memory](../PerformanceBezier/UIBezierPath+CacheStatistics.h:PBCacheStatistics)
[^4]: [Release drawing and joining samples](drawing-benchmark.csv)
[^5]: [Drawing workload and cache snapshots](../PerformanceBezierTests/PerformanceBezierCPUTest.m:PerformanceBezierCPUTest.benchmarkDrawing)
[^6]: [Mutation workload and geometry checks](../PerformanceBezierTests/PerformanceBezierCPUTest.m:PerformanceBezierCPUTest.testPathMutationTiming)
