//
//  MPResourceWatcherSetTests.m
//  MacDownTests
//
//  Tests for MPResourceWatcherSet.
//  Related to GitHub issue #110.
//

#import <XCTest/XCTest.h>
#import <stdio.h>
#import "MPResourceWatcherSet.h"

@interface MPResourceWatcherSetTests : XCTestCase <MPResourceWatcherSetDelegate>
@property (strong) MPResourceWatcherSet *watcherSet;
@property (strong) NSString *testDirectory;
@property (strong) NSFileManager *fileManager;
@property (strong) NSMutableArray<NSString *> *changedPaths;
@property (strong) XCTestExpectation *changeExpectation;
@end

@implementation MPResourceWatcherSetTests

- (void)setUp
{
    [super setUp];
    self.fileManager = [NSFileManager defaultManager];
    NSString *tempDir = NSTemporaryDirectory();
    self.testDirectory = [tempDir stringByAppendingPathComponent:
                          [[NSUUID UUID] UUIDString]];
    [self.fileManager createDirectoryAtPath:self.testDirectory
               withIntermediateDirectories:YES
                                attributes:nil
                                     error:nil];
    self.changedPaths = [NSMutableArray array];
    self.watcherSet = [[MPResourceWatcherSet alloc] init];
    self.watcherSet.delegate = self;
}

- (void)tearDown
{
    [self.watcherSet stopAll];
    if (self.testDirectory)
        [self.fileManager removeItemAtPath:self.testDirectory error:nil];
    [super tearDown];
}

- (NSString *)createTestFileWithName:(NSString *)name
{
    NSString *path = [self.testDirectory stringByAppendingPathComponent:name];
    [@"content" writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:nil];
    return path;
}

// Simulate an atomic save: write to a temp file, then use rename(2) to atomically
// replace the target. This is exactly what image editors (Preview, Photoshop, etc.)
// do, and it fires VNODE_DELETE/VNODE_RENAME on the original inode.
- (void)atomicallySaveContent:(NSString *)content toPath:(NSString *)path
{
    NSString *tempPath = [path stringByAppendingString:@".tmp"];
    [content writeToFile:tempPath atomically:NO encoding:NSUTF8StringEncoding error:nil];
    rename(tempPath.fileSystemRepresentation, path.fileSystemRepresentation);
}

#pragma mark - MPResourceWatcherSetDelegate

- (void)resourceWatcherSet:(MPResourceWatcherSet *)set
    didDetectChangeAtPath:(NSString *)path
{
    [self.changedPaths addObject:path];
    if (self.changeExpectation)
        [self.changeExpectation fulfill];
}

#pragma mark - Tests

- (void)testInitiallyEmpty
{
    XCTAssertEqual(self.watcherSet.watchedPaths.count, 0u);
}

- (void)testUpdateAddsWatchers
{
    NSString *path1 = [self createTestFileWithName:@"a.png"];
    NSString *path2 = [self createTestFileWithName:@"b.png"];
    [self.watcherSet updateWatchedPaths:[NSSet setWithArray:@[path1, path2]]];
    XCTAssertEqual(self.watcherSet.watchedPaths.count, 2u);
    XCTAssertTrue([self.watcherSet.watchedPaths containsObject:path1]);
    XCTAssertTrue([self.watcherSet.watchedPaths containsObject:path2]);
}

- (void)testUpdateRemovesStaleWatchers
{
    NSString *path1 = [self createTestFileWithName:@"a.png"];
    NSString *path2 = [self createTestFileWithName:@"b.png"];
    [self.watcherSet updateWatchedPaths:[NSSet setWithArray:@[path1, path2]]];
    [self.watcherSet updateWatchedPaths:[NSSet setWithObject:path1]];
    XCTAssertEqual(self.watcherSet.watchedPaths.count, 1u);
    XCTAssertTrue([self.watcherSet.watchedPaths containsObject:path1]);
    XCTAssertFalse([self.watcherSet.watchedPaths containsObject:path2]);
}

- (void)testUpdateKeepsExistingWatchers
{
    NSString *path = [self createTestFileWithName:@"keep.png"];
    [self.watcherSet updateWatchedPaths:[NSSet setWithObject:path]];
    [self.watcherSet updateWatchedPaths:[NSSet setWithObject:path]];
    XCTAssertEqual(self.watcherSet.watchedPaths.count, 1u);
}

- (void)testUpdateWithEmptySetRemovesAll
{
    NSString *path = [self createTestFileWithName:@"remove.png"];
    [self.watcherSet updateWatchedPaths:[NSSet setWithObject:path]];
    [self.watcherSet updateWatchedPaths:[NSSet set]];
    XCTAssertEqual(self.watcherSet.watchedPaths.count, 0u);
}

- (void)testSkipsNonexistentFiles
{
    NSString *path = [self.testDirectory stringByAppendingPathComponent:@"nope.png"];
    [self.watcherSet updateWatchedPaths:[NSSet setWithObject:path]];
    XCTAssertEqual(self.watcherSet.watchedPaths.count, 0u);
}

- (void)testSkipsUnwatchablePath
{
    // An unwatchable path (here an empty string, but in practice a remote
    // volume) must be rejected before a watcher is constructed and never
    // stored. Related to #478.
    [self.watcherSet updateWatchedPaths:[NSSet setWithObject:@""]];
    XCTAssertEqual(self.watcherSet.watchedPaths.count, 0u);
}

- (void)testDelegateCalledOnChange
{
    NSString *path = [self createTestFileWithName:@"watch.png"];
    [self.watcherSet updateWatchedPaths:[NSSet setWithObject:path]];

    self.changeExpectation = [self expectationWithDescription:@"delegate called"];

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.2 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        [@"modified" writeToFile:path atomically:NO
                        encoding:NSUTF8StringEncoding error:nil];
    });

    [self waitForExpectationsWithTimeout:5.0 handler:nil];
    XCTAssertTrue([self.changedPaths containsObject:path]);
}

- (void)testStopAll
{
    NSString *path1 = [self createTestFileWithName:@"x.png"];
    NSString *path2 = [self createTestFileWithName:@"y.png"];
    [self.watcherSet updateWatchedPaths:[NSSet setWithArray:@[path1, path2]]];
    [self.watcherSet stopAll];
    XCTAssertEqual(self.watcherSet.watchedPaths.count, 0u);
}

- (void)testStopAllMultipleTimesIsSafe
{
    NSString *path = [self createTestFileWithName:@"safe.png"];
    [self.watcherSet updateWatchedPaths:[NSSet setWithObject:path]];
    XCTAssertNoThrow([self.watcherSet stopAll]);
    XCTAssertNoThrow([self.watcherSet stopAll]);
}

// Tests for GitHub issue #349: atomic-save recovery.

- (void)testDelegateCalledOnAtomicSave
{
    // Create the watched file and register it.
    NSString *path = [self createTestFileWithName:@"atomic.png"];
    [self.watcherSet updateWatchedPaths:[NSSet setWithObject:path]];

    self.changeExpectation = [self expectationWithDescription:@"delegate called after atomic save"];

    // After a short delay, simulate an atomic save: write to a temp file then
    // rename it over the watched path. This is exactly what editors like vim
    // and many frameworks do — it fires RENAME/DELETE on the original inode.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.1 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        [self atomicallySaveContent:@"updated content" toPath:path];
    });

    // 2.0s timeout: atomic save fires at 0.1s, recovery has a 300ms delay,
    // leaving over 1.6s of buffer.
    [self waitForExpectationsWithTimeout:2.0 handler:nil];

    XCTAssertTrue([self.changedPaths containsObject:path],
                  @"Delegate should have been called with the watched path after atomic save");
}

- (void)testWatcherReestablishedAfterAtomicSave
{
    // Create the watched file and register it.
    NSString *path = [self createTestFileWithName:@"rewatch.png"];
    [self.watcherSet updateWatchedPaths:[NSSet setWithObject:path]];

    // Phase 1: simulate an atomic save and wait for the recovery notification.
    self.changeExpectation = [self expectationWithDescription:@"first notification: atomic save recovery"];

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.1 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        [self atomicallySaveContent:@"updated content" toPath:path];
    });

    [self waitForExpectationsWithTimeout:2.0 handler:nil];

    // Phase 2: perform a direct (non-atomic) write and verify the watcher
    // fires again, proving it was re-established after recovery.
    self.changeExpectation = [self expectationWithDescription:@"second notification: direct write after recovery"];

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.1 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        [@"second update" writeToFile:path
                           atomically:NO
                             encoding:NSUTF8StringEncoding
                                error:nil];
    });

    [self waitForExpectationsWithTimeout:2.0 handler:nil];

    // changedPaths accumulates across both phases; path should appear at least twice.
    NSUInteger count = [[self.changedPaths filteredArrayUsingPredicate:
                         [NSPredicate predicateWithFormat:@"SELF == %@", path]] count];
    XCTAssertGreaterThanOrEqual(count, 2u,
        @"Watcher should have fired at least twice — once on recovery, once on subsequent write");
}

// Beginning to watch is reported to the caller, not to the delegate.

- (void)testUpdateReturnsNewlyWatchedPaths
{
    NSString *path1 = [self createTestFileWithName:@"first.png"];
    NSString *path2 = [self createTestFileWithName:@"second.png"];
    NSString *missing =
        [self.testDirectory stringByAppendingPathComponent:@"nope.png"];

    NSSet *added = [self.watcherSet updateWatchedPaths:
                    [NSSet setWithArray:@[path1, missing, @""]]];
    XCTAssertEqualObjects(added, [NSSet setWithObject:path1],
                          @"Only paths whose watcher started are returned");

    added = [self.watcherSet updateWatchedPaths:
             [NSSet setWithArray:@[path1, path2, missing]]];
    XCTAssertEqualObjects(added, [NSSet setWithObject:path2],
                          @"A path already watched is not returned again");

    added = [self.watcherSet updateWatchedPaths:
             [NSSet setWithArray:@[path1, path2]]];
    XCTAssertEqualObjects(added, [NSSet set],
                          @"Nothing is returned when nothing was added");

    [self.watcherSet stopAll];
    added = [self.watcherSet updateWatchedPaths:[NSSet setWithObject:path1]];
    XCTAssertEqualObjects(added, [NSSet setWithObject:path1],
                          @"A path watched again after stopAll is returned");
}

- (void)testInstallingWatchersDoesNotNotifyDelegate
{
    NSString *path1 = [self createTestFileWithName:@"quiet-1.png"];
    NSString *path2 = [self createTestFileWithName:@"quiet-2.png"];
    [self.watcherSet updateWatchedPaths:[NSSet setWithArray:@[path1, path2]]];

    // Let any deferred notification arrive before checking.
    [[NSRunLoop currentRunLoop]
        runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.2]];

    XCTAssertEqualObjects(self.changedPaths, @[],
                          @"Beginning to watch a file is not a change to it");
}

- (void)testPendingAtomicRecoveryDoesNotRestartAfterStopAll {
    NSString *path = [self createTestFileWithName:@"stop-recovery.png"];
    [self.watcherSet updateWatchedPaths:[NSSet setWithObject:path]];
    [self atomicallySaveContent:@"replacement" toPath:path];
    XCTestExpectation *finished = [self expectationWithDescription:@"recovery delay expired"];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.15 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        [self.watcherSet stopAll];
    });
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{ [finished fulfill]; });
    [self waitForExpectationsWithTimeout:2 handler:nil];
    XCTAssertEqual(self.watcherSet.watchedPaths.count, 0u);
    XCTAssertEqual(self.changedPaths.count, 1u);
}

- (void)testAtomicRecoveryCannotReplaceWatcherAfterStopAndReadd {
    NSString *path = [self createTestFileWithName:@"generation.png"];
    NSSet *paths = [NSSet setWithObject:path];
    [self.watcherSet updateWatchedPaths:paths];
    [self atomicallySaveContent:@"new inode" toPath:path];
    XCTestExpectation *finished = [self expectationWithDescription:@"old recovery expires"];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.15 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        [self.watcherSet stopAll];
        [self.watcherSet updateWatchedPaths:paths];
    });
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        XCTAssertEqualObjects(self.watcherSet.watchedPaths, paths);
        XCTAssertEqual(self.changedPaths.count, 2u);
        [finished fulfill];
    });
    [self waitForExpectations:@[finished] timeout:2.0];
}

@end
