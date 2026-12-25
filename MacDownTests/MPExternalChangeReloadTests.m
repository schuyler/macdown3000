//
//  MPExternalChangeReloadTests.m
//  MacDownTests
//
//  Tests for how MPDocument reacts to changes made to the open file by another
//  application: how many notifications survive to become a decision, whether
//  that decision is a dialog or a silent reload, and what happens to the caret.
//
//  Created for Issue #543: Reduce number of popup 'keep/discard' dialogs.
//

#import <XCTest/XCTest.h>
#import "MPDocument.h"
#import "MPPreferences.h"
#import "MPRenderer.h"
#import "MPEditorView.h"
#import "HGMarkdownHighlighter.h"
#import "MPDocumentWindowTestSupport.h"


#pragma mark - Test Infrastructure

// Expose the private external-change machinery under test.
@interface MPDocument (ExternalChangeTesting)
@property (nonatomic) BOOL isSelfSaving;
@property (nonatomic) BOOL externalChangeCoalescePending;
@property (nonatomic) BOOL externalChangePromptVisible;
@property (nonatomic) NSTimeInterval externalChangeCoalesceInterval;
@property (nonatomic) NSUInteger externalReloadScrollGeneration;
@property (nonatomic, copy) void (^externalChangePromptPresenter)(void (^)(BOOL));
@property (nonatomic, copy) void (^externalChangeReloadFailurePresenter)(NSError *);
@property (strong) MPRenderer *renderer;
@property (strong) HGMarkdownHighlighter *highlighter;
@property (weak) MPEditorView *editor;
@property (copy) NSString *loadedString;
- (void)handleExternalFileChange;
- (void)stopFileWatching;
- (void)processExternalFileChange;
- (BOOL)shouldPromptBeforeReloadingExternalChanges;
- (void)promptForReloadWithExternalChanges;
- (void)reloadFromDisk;
- (void)reloadFromLoadedString;
+ (NSRange)selectionRange:(NSRange)range clampedToLength:(NSUInteger)length;
@end


// Counts the decisions that survive coalescing, without performing any of the
// file I/O a real decision would.
@interface MPCoalescingSpyDocument : MPDocument
@property (nonatomic) NSUInteger processCount;
@end

@implementation MPCoalescingSpyDocument
- (void)processExternalFileChange { self.processCount++; }
@end


// Counts reloads and lets a test dictate the document's dirty state, so the
// prompt/silent decision can be driven directly.
@interface MPPromptSpyDocument : MPDocument
@property (nonatomic) NSUInteger reloadCount;
@property (nonatomic) BOOL stubbedDocumentEdited;
@end

@implementation MPPromptSpyDocument
- (void)reloadFromDisk { self.reloadCount++; }
- (BOOL)isDocumentEdited { return self.stubbedDocumentEdited; }
@end


// Runs the real -processExternalFileChange, but counts the two outcomes it can
// reach instead of touching disk or showing a sheet. This lets the decision
// method's own guards (self-save re-check, file-URL guard, modification-date
// check, prompt-vs-silent branch) be exercised end-to-end rather than only in
// isolated pieces.
@interface MPProcessSpyDocument : MPDocument
@property (nonatomic) NSUInteger reloadCount;
@property (nonatomic) NSUInteger promptCount;
@property (nonatomic) BOOL stubbedDocumentEdited;
@end

@implementation MPProcessSpyDocument
- (void)reloadFromDisk { self.reloadCount++; }
- (void)promptForReloadWithExternalChanges { self.promptCount++; }
- (BOOL)isDocumentEdited { return self.stubbedDocumentEdited; }
@end


// Serialize the actual snapshot, then fail the write before any bytes commit.
@interface MPFailingSaveDocument : MPDocument
@property BOOL failSerialization;
@end
@implementation MPFailingSaveDocument
- (NSData *)dataOfType:(NSString *)type error:(NSError **)error {
    NSData *data = [super dataOfType:type error:error];
    if (!self.failSerialization) return data;
    if (error) *error = [NSError errorWithDomain:NSCocoaErrorDomain
        code:NSFileWriteUnknownError userInfo:nil];
    return nil;
}
@end

// Renderer and highlighter stand-ins, so reloadFromLoadedString's
// (editor && renderer && highlighter) guard is satisfied without kicking off
// real background work.
@interface MPInertRenderer : MPRenderer
@end

@implementation MPInertRenderer
- (void)parseAndRenderNow {}
@end

@interface MPInertHighlighter : HGMarkdownHighlighter
@end

@implementation MPInertHighlighter
- (void)parseAndHighlightNow {}
- (void)clearHighlighting {}
- (void)readClearTextStylesFromTextView {}
@end


// Counts the reverts NSDocument asks for.
@interface MPRevertSpyDocument : MPDocument
@property (nonatomic) NSUInteger revertCount;
@end

@implementation MPRevertSpyDocument

- (BOOL)revertToContentsOfURL:(NSURL *)url ofType:(NSString *)typeName
                        error:(NSError **)outError
{
    BOOL reverted = [super revertToContentsOfURL:url ofType:typeName
                                           error:outError];
    self.revertCount++;
    return reverted;
}

@end


@interface MPExternalChangeReloadTests : XCTestCase
@property (strong) MPEditorView *editor;
@property (strong) NSScrollView *scrollView;
@end


@implementation MPExternalChangeReloadTests

// dispatch_after targets the main queue, and XCTest runs on the main thread, so
// the queue is only drained while the run loop is spinning.
- (void)spinRunLoopForInterval:(NSTimeInterval)interval
{
    [[NSRunLoop currentRunLoop]
        runUntilDate:[NSDate dateWithTimeIntervalSinceNow:interval]];
}

// A fixed-duration spin assumes the coalescing window reliably elapses within
// some fixed margin over externalChangeCoalesceInterval. Under a loaded or
// coverage-instrumented CI runner that margin isn't reliable, and the spin can
// expire before dispatch_after's block has actually run — this polls in short
// increments instead, returning as soon as the count is reached (or the
// generous timeout is, whichever comes first), so the common case is still
// fast and a slow one doesn't produce a false failure.
- (void)waitForProcessCount:(NSUInteger)count
                  onDocument:(MPCoalescingSpyDocument *)doc
                     timeout:(NSTimeInterval)timeout
{
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:timeout];
    while (doc.processCount < count && deadline.timeIntervalSinceNow > 0)
        [[NSRunLoop currentRunLoop]
            runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
}

- (MPCoalescingSpyDocument *)coalescingDocument
{
    MPCoalescingSpyDocument *doc = [[MPCoalescingSpyDocument alloc] init];
    doc.externalChangeCoalesceInterval = 0.02;
    return doc;
}

// Wires the three collaborators reloadFromLoadedString requires. The editor is
// a weak property on MPDocument, so the test case holds it alive.
- (void)wireEditorInto:(MPDocument *)doc
{
    MPEditorView *editor = [[MPEditorView alloc] initWithFrame:NSMakeRect(0, 0, 400, 400)];
    self.editor = editor;
    doc.editor = editor;
    doc.renderer = [[MPInertRenderer alloc] init];
    doc.highlighter = [[MPInertHighlighter alloc] initWithTextView:editor
                                                      waitInterval:0.0];
}

// Embeds the editor in a real NSScrollView so reloadFromLoadedString's
// scroll-restoration branch (only taken when the editor has an enclosing scroll
// view) is actually entered. Returns the scroll view for the caller to drive.
- (NSScrollView *)wireScrollableEditorInto:(MPDocument *)doc
{
    NSScrollView *scrollView =
        [[NSScrollView alloc] initWithFrame:NSMakeRect(0, 0, 400, 200)];
    scrollView.hasVerticalScroller = YES;
    MPEditorView *editor =
        [[MPEditorView alloc] initWithFrame:NSMakeRect(0, 0, 400, 200)];
    editor.verticallyResizable = YES;
    editor.horizontallyResizable = NO;
    scrollView.documentView = editor;

    // The scroll view must outlive this method: reloadFromLoadedString only
    // takes its restoration branch while editor.enclosingScrollView is non-nil.
    self.scrollView = scrollView;
    self.editor = editor;
    doc.editor = editor;
    doc.renderer = [[MPInertRenderer alloc] init];
    doc.highlighter = [[MPInertHighlighter alloc] initWithTextView:editor
                                                      waitInterval:0.0];
    return scrollView;
}

// Writes a throwaway file and schedules its removal, returning its URL. Used by
// the tests that drive the real -processExternalFileChange, which reads the
// file's on-disk modification date.
- (NSURL *)writeTempFileWithContents:(NSString *)contents
{
    NSString *name = [NSString stringWithFormat:@"MPExtChange-%@.md",
                      [[NSProcessInfo processInfo] globallyUniqueString]];
    NSURL *url = [[NSURL fileURLWithPath:NSTemporaryDirectory()]
                  URLByAppendingPathComponent:name];
    [contents writeToURL:url atomically:YES
                encoding:NSUTF8StringEncoding error:NULL];
    [self addTeardownBlock:^{
        [[NSFileManager defaultManager] removeItemAtURL:url error:NULL];
    }];
    return url;
}

- (void)tearDown
{
    self.editor = nil;
    self.scrollView = nil;
    [super tearDown];
}


#pragma mark - Coalescing of Watcher Notifications (Issue #543, point 1)

// A chunked external save arrives as several vnode write notifications. They
// should produce one decision, not one per chunk.
- (void)testBurstOfNotificationsProducesASingleDecision
{
    MPCoalescingSpyDocument *doc = [self coalescingDocument];

    for (NSUInteger i = 0; i < 5; i++)
        [doc handleExternalFileChange];

    [self waitForProcessCount:1 onDocument:doc timeout:5.0];

    XCTAssertEqual(doc.processCount, 1u,
                   @"Five notifications inside the coalescing window must "
                    "collapse into one reload decision");
}

// Coalescing must not swallow genuinely separate saves — once the window has
// closed, the next notification gets its own decision.
- (void)testNotificationAfterCoalescingWindowProducesAnotherDecision
{
    MPCoalescingSpyDocument *doc = [self coalescingDocument];

    [doc handleExternalFileChange];
    [self waitForProcessCount:1 onDocument:doc timeout:5.0];
    [doc handleExternalFileChange];
    [self waitForProcessCount:2 onDocument:doc timeout:5.0];

    XCTAssertEqual(doc.processCount, 2u,
                   @"A notification arriving after the window closed is a "
                    "separate save and deserves its own decision");
}

// The reporter's core complaint: changes that land while the dialog is up must
// not be remembered and replayed as further dialogs.
- (void)testNotificationsAreDroppedWhileThePromptIsVisible
{
    MPCoalescingSpyDocument *doc = [self coalescingDocument];
    doc.externalChangePromptVisible = YES;

    for (NSUInteger i = 0; i < 3; i++)
        [doc handleExternalFileChange];

    [self spinRunLoopForInterval:0.2];

    XCTAssertEqual(doc.processCount, 0u,
                   @"While a keep/discard dialog is pending, further changes "
                    "must be dropped rather than queued behind it");
}

// Once the user answers, the document must be responsive to new changes again.
- (void)testNotificationsResumeAfterThePromptIsDismissed
{
    MPCoalescingSpyDocument *doc = [self coalescingDocument];
    doc.externalChangePromptVisible = YES;
    [doc handleExternalFileChange];
    [self spinRunLoopForInterval:0.1];

    doc.externalChangePromptVisible = NO;
    [doc handleExternalFileChange];
    [self waitForProcessCount:1 onDocument:doc timeout:5.0];

    XCTAssertEqual(doc.processCount, 1u,
                   @"Dropping notifications must stop as soon as the dialog "
                    "is dismissed");
}

// Pre-existing behaviour (issue #290) that the rewrite must not lose: our own
// writes are not external changes.
- (void)testSelfSaveNotificationsAreIgnored
{
    MPCoalescingSpyDocument *doc = [self coalescingDocument];
    doc.isSelfSaving = YES;

    [doc handleExternalFileChange];
    [self spinRunLoopForInterval:0.2];

    XCTAssertEqual(doc.processCount, 0u,
                   @"A notification raised by the document's own save must not "
                    "trigger a reload decision");
}


#pragma mark - Prompt Re-entrancy (Issue #543, point 1)

// AppKit queues sheets rather than collapsing them, so the guard has to live in
// MacDown rather than being left to the frameworks.
- (void)testOnlyOnePromptIsPresentedWhileOneIsOutstanding
{
    MPPromptSpyDocument *doc = [[MPPromptSpyDocument alloc] init];
    __block NSUInteger presentCount = 0;
    doc.externalChangePromptPresenter = ^(void (^completion)(BOOL)) {
        // Deliberately never invoked: models a dialog still awaiting an answer.
        (void)completion;
        presentCount++;
    };

    [doc promptForReloadWithExternalChanges];
    [doc promptForReloadWithExternalChanges];
    [doc promptForReloadWithExternalChanges];

    XCTAssertEqual(presentCount, 1u,
                   @"A second dialog must not be presented while the first is "
                    "still awaiting an answer");
}

- (void)testPromptCanBePresentedAgainAfterItIsAnswered
{
    MPPromptSpyDocument *doc = [[MPPromptSpyDocument alloc] init];
    __block NSUInteger presentCount = 0;
    __block void (^pendingCompletion)(BOOL) = nil;
    doc.externalChangePromptPresenter = ^(void (^completion)(BOOL)) {
        presentCount++;
        pendingCompletion = [completion copy];
    };

    [doc promptForReloadWithExternalChanges];
    pendingCompletion(NO);                       // user chose "Keep"
    [doc promptForReloadWithExternalChanges];

    XCTAssertEqual(presentCount, 2u,
                   @"A change arriving after the dialog was answered must be "
                    "able to raise a new dialog");
}

- (void)testDiscardReloadsFromDisk
{
    MPPromptSpyDocument *doc = [[MPPromptSpyDocument alloc] init];
    doc.fileURL = [self writeTempFileWithContents:@"on disk\n"];
    doc.externalChangePromptPresenter = ^(void (^completion)(BOOL)) {
        completion(YES);
    };

    [doc promptForReloadWithExternalChanges];

    XCTAssertEqual(doc.reloadCount, 1u,
                   @"Choosing Discard must reload the file from disk");
    XCTAssertFalse(doc.externalChangePromptVisible,
                   @"The guard must be cleared once the dialog is answered");
}

- (void)testDiscardAfterSaveAsDoesNotReloadTheNewFile
{
    MPPromptSpyDocument *doc = [[MPPromptSpyDocument alloc] init];
    doc.fileURL = [self writeTempFileWithContents:@"original file\n"];
    __block void (^pendingCompletion)(BOOL);
    doc.externalChangePromptPresenter = ^(void (^completion)(BOOL)) {
        pendingCompletion = [completion copy];
    };
    [doc promptForReloadWithExternalChanges];
    doc.fileURL = [self writeTempFileWithContents:@"new file\n"];
    pendingCompletion(YES);
    XCTAssertEqual(doc.reloadCount, 0u);
    XCTAssertFalse(doc.externalChangePromptVisible);
}

- (void)testDiscardAfterCloseDoesNotReload
{
    MPPromptSpyDocument *doc = [[MPPromptSpyDocument alloc] init];
    doc.fileURL = [self writeTempFileWithContents:@"on disk\n"];
    __block void (^pendingCompletion)(BOOL);
    doc.externalChangePromptPresenter = ^(void (^completion)(BOOL)) {
        pendingCompletion = [completion copy];
    };
    [doc promptForReloadWithExternalChanges];
    [doc close];
    pendingCompletion(YES);
    XCTAssertEqual(doc.reloadCount, 0u);
    XCTAssertFalse(doc.externalChangePromptVisible);
}

- (void)testKeepLeavesTheEditorAlone
{
    MPPromptSpyDocument *doc = [[MPPromptSpyDocument alloc] init];
    doc.externalChangePromptPresenter = ^(void (^completion)(BOOL)) {
        completion(NO);
    };

    [doc promptForReloadWithExternalChanges];

    XCTAssertEqual(doc.reloadCount, 0u,
                   @"Choosing Keep must leave the editor's contents untouched");
    XCTAssertFalse(doc.externalChangePromptVisible,
                   @"The guard must be cleared once the dialog is answered");
}


#pragma mark - Presentation Without a Window

// Every other test in this file installs externalChangePromptPresenter, so none of
// them reach the real presentation path. This one deliberately does not: a headless
// test host has no window to sheet from, and any test anywhere in the suite that
// pairs a live document with an external write lands here. The branch must answer
// the prompt itself — entering a modal session in a process with no one to dismiss
// it blocks the main thread for the rest of the run.
- (void)testPromptWithoutAWindowAnswersItselfInsteadOfBlocking
{
    MPPromptSpyDocument *doc = [[MPPromptSpyDocument alloc] init];
    XCTAssertNil(doc.windowForSheet,
                 @"Precondition: a headless document has no window to sheet from");
    XCTAssertNil(doc.externalChangePromptPresenter,
                 @"Precondition: the real presentation path must be under test");

    [doc promptForReloadWithExternalChanges];

    XCTAssertEqual(doc.reloadCount, 0u,
                   @"With no one able to answer, unsaved edits must be kept rather "
                    "than discarded");
    XCTAssertFalse(doc.externalChangePromptVisible,
                   @"The guard must be cleared, or every later external change on "
                    "this document is silently dropped");
}


#pragma mark - Prompt vs. Silent Reload (Issue #543, point 2)

// The regression this issue reports: Auto Save off used to force a dialog even
// when the document was pristine and there was nothing to keep.
// editorAutoSave is a shared singleton setting, so it is restored in a teardown
// block rather than inline — a failed assertion mid-test would otherwise skip an
// inline restore and leak the change into every test that follows.
- (void)setEditorAutoSave:(BOOL)autoSave
{
    MPPreferences *prefs = [MPPreferences sharedInstance];
    BOOL original = prefs.editorAutoSave;
    [self addTeardownBlock:^{ prefs.editorAutoSave = original; }];
    prefs.editorAutoSave = autoSave;
}

- (void)testCleanDocumentDoesNotPromptWhenAutoSaveIsOff
{
    [self setEditorAutoSave:NO];

    MPPromptSpyDocument *doc = [[MPPromptSpyDocument alloc] init];
    doc.stubbedDocumentEdited = NO;

    XCTAssertFalse([doc shouldPromptBeforeReloadingExternalChanges],
                   @"An unmodified document has nothing to lose, so an external "
                    "change should reload silently even with Auto Save off");
}

// The other half of the contract: unsaved work must still be defended, and the
// Auto Save setting must not change that either way.
- (void)testEditedDocumentPromptsRegardlessOfAutoSaveSetting
{
    MPPromptSpyDocument *doc = [[MPPromptSpyDocument alloc] init];
    doc.stubbedDocumentEdited = YES;

    [self setEditorAutoSave:YES];
    XCTAssertTrue([doc shouldPromptBeforeReloadingExternalChanges],
                  @"Unsaved changes must always be defended by a dialog");

    [self setEditorAutoSave:NO];
    XCTAssertTrue([doc shouldPromptBeforeReloadingExternalChanges],
                  @"Unsaved changes must always be defended by a dialog");
}


#pragma mark - Decision Path End-to-End (Issue #543)

// These drive the real -processExternalFileChange (not a spy override) so its
// own guards are exercised together, the way they ship.

// The coalescing window can straddle the start of one of our own saves, so the
// decision method re-checks isSelfSaving even though the entry point already did.
- (void)testProcessDoesNothingDuringASelfSave
{
    MPProcessSpyDocument *doc = [[MPProcessSpyDocument alloc] init];
    doc.isSelfSaving = YES;

    [doc processExternalFileChange];

    XCTAssertEqual(doc.reloadCount, 0u,
                   @"A change seen mid self-save must not reload");
    XCTAssertEqual(doc.promptCount, 0u,
                   @"A change seen mid self-save must not prompt");
}

// An untitled document has no file on disk to reconcile against.
- (void)testProcessDoesNothingWithoutAFileURL
{
    MPProcessSpyDocument *doc = [[MPProcessSpyDocument alloc] init];
    XCTAssertNil(doc.fileURL, @"Precondition: the document has no file URL");

    [doc processExternalFileChange];

    XCTAssertEqual(doc.reloadCount, 0u,
                   @"With no backing file there is nothing to reload");
    XCTAssertEqual(doc.promptCount, 0u,
                   @"With no backing file there is nothing to prompt about");
}

// A spurious notification whose on-disk date matches what we last read
// is not a real change and must not reload.
- (void)testProcessDoesNotReloadWhenModificationDateIsUnchanged
{
    NSURL *url = [self writeTempFileWithContents:@"on disk\n"];
    NSDate *diskDate = [[NSFileManager defaultManager]
        attributesOfItemAtPath:url.path error:NULL][NSFileModificationDate];

    MPProcessSpyDocument *doc = [[MPProcessSpyDocument alloc] init];
    doc.fileURL = url;
    doc.fileModificationDate = diskDate;
    doc.stubbedDocumentEdited = NO;

    [doc processExternalFileChange];

    XCTAssertEqual(doc.reloadCount, 0u,
                   @"A notification with no newer content on disk must not "
                    "trigger a reload");
    XCTAssertEqual(doc.promptCount, 0u);
}

// Restoring a backup or copying with preserved timestamps can replace the
// contents with an older file. Real disk reads and the editor must still be
// reconciled; unsaved local edits require the same keep/discard decision.
- (void)testPreservedTimestampReplacementReloadsOrProtectsUnsavedWork
{
    for (NSNumber *offset in @[@(-3600), @0]) {
    for (NSNumber *choice in @[@(-1), @0, @1]) {
        NSURL *url = [self writeTempFileWithContents:@"original\n"];
        // Integer seconds survive the filesystem NSDate round trip exactly.
        XCTAssertTrue([[NSFileManager defaultManager] setAttributes:
            @{NSFileModificationDate:[NSDate dateWithTimeIntervalSince1970:1700000000]}
            ofItemAtPath:url.path error:NULL]);
        MPDocument *doc = [MPDocument new];
        [self wireEditorInto:doc];
        doc.fileURL = url;
        doc.fileType = @"net.daringfireball.markdown";
        XCTAssertTrue([doc readFromURL:url ofType:doc.fileType error:NULL]);
        NSDate *originalDate = [[NSFileManager defaultManager]
            attributesOfItemAtPath:url.path error:NULL][NSFileModificationDate];
        doc.fileModificationDate = originalDate;
        BOOL edited = choice.integerValue >= 0;
        if (edited) {
            self.editor.string = @"unsaved local work\n";
            [doc updateChangeCount:NSChangeDone];
        }
        XCTAssertEqual(doc.isDocumentEdited, edited);
        XCTAssertTrue([@"restored backup\n" writeToURL:url atomically:YES
            encoding:NSUTF8StringEncoding error:NULL]);
        NSDate *olderDate = [originalDate dateByAddingTimeInterval:offset.doubleValue];
        XCTAssertTrue([[NSFileManager defaultManager] setAttributes:
            @{NSFileModificationDate:olderDate} ofItemAtPath:url.path error:NULL]);
        NSDate *diskDate = [[NSFileManager defaultManager]
            attributesOfItemAtPath:url.path error:NULL][NSFileModificationDate];
        XCTAssertEqual([diskDate compare:originalDate], offset.boolValue ? NSOrderedAscending : NSOrderedSame);
        __block NSUInteger prompts = 0;
        doc.externalChangePromptPresenter = ^(void (^completion)(BOOL)) {
            prompts++;
            completion(choice.boolValue);
        };
        @try {
            [doc processExternalFileChange];
            XCTAssertEqual(prompts, edited ? 1u : 0u);
            BOOL keep = edited && !choice.boolValue;
            XCTAssertEqualObjects(self.editor.string,
                keep ? @"unsaved local work\n" : @"restored backup\n");
            XCTAssertEqual(doc.isDocumentEdited, keep);
            XCTAssertEqualObjects([NSString stringWithContentsOfURL:url
                encoding:NSUTF8StringEncoding error:NULL], @"restored backup\n");
            if (!keep) XCTAssertEqualObjects(doc.fileModificationDate, diskDate);
        } @finally {
            [doc updateChangeCount:NSChangeCleared];
            [doc close];
        }
    }
    }
}

// Normalized editor text and unsaved changes are not the disk baseline.
- (void)testUnchangedCRLFFileDoesNotReloadDirtyNormalizedEditor
{
    NSURL *url = [self writeTempFileWithContents:@"original\r\n"];
    MPProcessSpyDocument *doc = [MPProcessSpyDocument new];
    doc.fileURL = url;
    doc.fileType = @"net.daringfireball.markdown";
    XCTAssertTrue([doc readFromURL:url ofType:doc.fileType error:NULL]);
    doc.fileModificationDate = [[NSFileManager defaultManager]
        attributesOfItemAtPath:url.path error:NULL][NSFileModificationDate];
    doc.stubbedDocumentEdited = YES;
    [doc processExternalFileChange];
    XCTAssertEqual(doc.reloadCount, 0u);
    XCTAssertEqual(doc.promptCount, 0u);
    [doc close];
}

- (void)testIdenticalBytesWithOlderTimestampDoNotPromptForDirtyDocument
{
    NSURL *url = [self writeTempFileWithContents:@"unchanged\r\n"];
    MPProcessSpyDocument *doc = [MPProcessSpyDocument new];
    doc.fileURL = url;
    doc.fileType = @"net.daringfireball.markdown";
    XCTAssertTrue([doc readFromURL:url ofType:doc.fileType error:NULL]);
    doc.fileModificationDate = [NSDate dateWithTimeIntervalSinceNow:3600];
    doc.stubbedDocumentEdited = YES;
    [doc processExternalFileChange];
    XCTAssertEqual(doc.promptCount, 0u);
    XCTAssertEqual(doc.reloadCount, 0u);
    [doc close];
}

// Issue #800: a sync client's rewrite has a newer date and the same bytes.
- (void)testIdenticalBytesWithNewerTimestampNeitherPromptNorReload
{
    NSURL *url = [self writeTempFileWithContents:@"unchanged\r\n"];
    NSDate *diskDate = [[NSFileManager defaultManager]
        attributesOfItemAtPath:url.path error:NULL][NSFileModificationDate];
    for (NSNumber *edited in @[@NO, @YES])
    {
        MPProcessSpyDocument *doc = [MPProcessSpyDocument new];
        doc.fileURL = url;
        doc.fileType = @"net.daringfireball.markdown";
        XCTAssertTrue([doc readFromURL:url ofType:doc.fileType error:NULL]);
        doc.fileModificationDate = [NSDate distantPast];
        doc.stubbedDocumentEdited = edited.boolValue;
        [doc processExternalFileChange];
        XCTAssertEqual(doc.promptCount, 0u);
        XCTAssertEqual(doc.reloadCount, 0u);
        XCTAssertEqualObjects(doc.fileModificationDate, diskDate,
                              @"The next save must not report a conflict");
        [doc close];
    }
}

- (void)testDiskBaselineTracksSuccessfulSavesButNotRecoveryOrFailedSaves
{
    for (NSNumber *operation in @[@0, @1, @2, @3, @4]) {
        NSURL *url = [self writeTempFileWithContents:@"original\n"];
        MPFailingSaveDocument *doc = [MPFailingSaveDocument new];
        [self wireEditorInto:doc];
        doc.fileURL = url;
        doc.fileType = @"net.daringfireball.markdown";
        XCTAssertTrue([doc readFromURL:url ofType:doc.fileType error:NULL]);
        self.editor.string = @"saved snapshot\n";
        NSURL *recovery = [self writeTempFileWithContents:@"recovery\n"];
        doc.failSerialization = operation.integerValue >= 3;
        BOOL saved;
        if (operation.integerValue == 0)
            saved = [doc writeToURL:url ofType:doc.fileType error:NULL];
        else if (operation.integerValue == 1)
            saved = [doc writeSafelyToURL:url ofType:doc.fileType
                forSaveOperation:NSSaveOperation error:NULL];
        else if (operation.integerValue == 2)
            saved = [doc writeSafelyToURL:recovery ofType:doc.fileType
                forSaveOperation:NSAutosaveElsewhereOperation error:NULL];
        else if (operation.integerValue == 3)
            saved = [doc writeToURL:url ofType:doc.fileType error:NULL];
        else
            saved = [doc writeSafelyToURL:url ofType:doc.fileType
                forSaveOperation:NSSaveOperation error:NULL];
        XCTAssertEqual(saved, operation.integerValue < 3);
        XCTAssertEqualObjects([NSString stringWithContentsOfURL:url
            encoding:NSUTF8StringEncoding error:NULL], operation.integerValue < 2
                ? @"saved snapshot\n" : @"original\n");
        doc.fileModificationDate = [[NSFileManager defaultManager]
            attributesOfItemAtPath:url.path error:NULL][NSFileModificationDate];
        doc.isSelfSaving = NO;
        self.editor.string = @"new unsaved edit\n";
        [doc updateChangeCount:NSChangeDone];
        __block NSUInteger prompts = 0;
        doc.externalChangePromptPresenter = ^(void (^completion)(BOOL)) {
            prompts++;
            completion(NO);
        };
        [doc processExternalFileChange];
        XCTAssertEqual(prompts, 0u);
        XCTAssertEqualObjects(self.editor.string, @"new unsaved edit\n");
        XCTAssertTrue(doc.isDocumentEdited);
        [doc updateChangeCount:NSChangeCleared];
        [doc close];
    }
}

// A genuinely newer file with nothing unsaved locally reloads silently.
- (void)testProcessReloadsSilentlyWhenFileIsNewerAndDocumentIsClean
{
    NSURL *url = [self writeTempFileWithContents:@"newer on disk\n"];

    MPProcessSpyDocument *doc = [[MPProcessSpyDocument alloc] init];
    doc.fileURL = url;
    doc.fileModificationDate = [NSDate distantPast];   // disk is newer
    doc.stubbedDocumentEdited = NO;

    [doc processExternalFileChange];

    XCTAssertEqual(doc.reloadCount, 1u,
                   @"A newer file with nothing unsaved must reload silently");
    XCTAssertEqual(doc.promptCount, 0u,
                   @"A clean document must not be interrupted with a dialog");
}

// The same newer file, but with unsaved local work, must ask before discarding.
- (void)testProcessPromptsWhenFileIsNewerAndDocumentIsEdited
{
    NSURL *url = [self writeTempFileWithContents:@"newer on disk\n"];

    MPProcessSpyDocument *doc = [[MPProcessSpyDocument alloc] init];
    doc.fileURL = url;
    doc.fileModificationDate = [NSDate distantPast];   // disk is newer
    doc.stubbedDocumentEdited = YES;

    [doc processExternalFileChange];

    XCTAssertEqual(doc.promptCount, 1u,
                   @"Unsaved work plus a newer file on disk must prompt");
    XCTAssertEqual(doc.reloadCount, 0u,
                   @"A prompt must not also silently reload");
}


#pragma mark - Selection Clamping (Issue #543)

- (void)testSelectionRangeInsideDocumentIsUnchanged
{
    NSRange result = [MPDocument selectionRange:NSMakeRange(4, 6)
                                clampedToLength:20];
    XCTAssertEqual(result.location, 4u);
    XCTAssertEqual(result.length, 6u);
}

- (void)testSelectionRangeAtVeryEndIsUnchanged
{
    NSRange result = [MPDocument selectionRange:NSMakeRange(10, 0)
                                clampedToLength:10];
    XCTAssertEqual(result.location, 10u);
    XCTAssertEqual(result.length, 0u);
}

- (void)testSelectionRangeBeyondEndCollapsesToEnd
{
    NSRange result = [MPDocument selectionRange:NSMakeRange(50, 3)
                                clampedToLength:10];
    XCTAssertEqual(result.location, 10u,
                   @"A caret past the end of the shortened file lands on the "
                    "last character position");
    XCTAssertEqual(result.length, 0u,
                   @"There is nothing left to select past the end");
}

- (void)testSelectionRangeOverrunningEndIsTruncated
{
    NSRange result = [MPDocument selectionRange:NSMakeRange(6, 30)
                                clampedToLength:10];
    XCTAssertEqual(result.location, 6u);
    XCTAssertEqual(result.length, 4u,
                   @"A selection that runs off the end is cut back to the "
                    "remaining text");
}

- (void)testSelectionRangeIntoAnEmptyDocumentCollapsesToZero
{
    NSRange result = [MPDocument selectionRange:NSMakeRange(7, 2)
                                clampedToLength:0];
    XCTAssertEqual(result.location, 0u);
    XCTAssertEqual(result.length, 0u);
}

- (void)testNotFoundSelectionRangeCollapsesToZero
{
    NSRange result = [MPDocument selectionRange:NSMakeRange(NSNotFound, 0)
                                clampedToLength:10];
    XCTAssertEqual(result.location, 0u,
                   @"An absent selection must not be clamped to the end of the "
                    "document");
    XCTAssertEqual(result.length, 0u);
}


#pragma mark - Caret Preservation Across Reload (Issue #543)

- (void)testReloadKeepsTheCaretWhereItWas
{
    MPDocument *doc = [[MPDocument alloc] init];
    [self wireEditorInto:doc];
    self.editor.string = @"# Title\n\nOriginal body text.\n";
    self.editor.selectedRange = NSMakeRange(12, 0);

    doc.loadedString = @"# Title\n\nBody text changed by another app.\n";
    [doc reloadFromLoadedString];

    XCTAssertEqual(self.editor.selectedRange.location, 12u,
                   @"A silent reload must not throw the caret back to the top "
                    "of the document");
}

- (void)testReloadKeepsAnActiveSelection
{
    MPDocument *doc = [[MPDocument alloc] init];
    [self wireEditorInto:doc];
    self.editor.string = @"abcdefghijklmnopqrstuvwxyz";
    self.editor.selectedRange = NSMakeRange(3, 5);

    doc.loadedString = @"abcdefghijklmnopqrstuvwxyz0123456789";
    [doc reloadFromLoadedString];

    XCTAssertEqual(self.editor.selectedRange.location, 3u);
    XCTAssertEqual(self.editor.selectedRange.length, 5u,
                   @"An active selection should survive a reload that leaves "
                    "its range in bounds");
}

- (void)testReloadClampsTheCaretWhenTheFileShrinks
{
    MPDocument *doc = [[MPDocument alloc] init];
    [self wireEditorInto:doc];
    self.editor.string = @"A long line of text that is about to get shorter.";
    self.editor.selectedRange = NSMakeRange(40, 0);

    doc.loadedString = @"Short.";
    [doc reloadFromLoadedString];

    XCTAssertEqual(self.editor.selectedRange.location, 6u,
                   @"A caret beyond the new end of file must be clamped to the "
                    "end rather than left out of bounds");
    XCTAssertEqualObjects(self.editor.string, @"Short.",
                          @"The reloaded content must still be applied");
}

// The editor is untouched on this path, so there is no prior caret to keep and
// nothing should blow up.
- (void)testReloadWithoutLoadedStringLeavesTheCaretAlone
{
    MPDocument *doc = [[MPDocument alloc] init];
    [self wireEditorInto:doc];
    self.editor.string = @"Unchanged content";
    self.editor.selectedRange = NSMakeRange(5, 2);

    doc.loadedString = nil;
    XCTAssertNoThrow([doc reloadFromLoadedString]);

    XCTAssertEqual(self.editor.selectedRange.location, 5u);
    XCTAssertEqual(self.editor.selectedRange.length, 2u);
}


#pragma mark - Scroll Restoration Across Reload (Issue #543)

// With the editor inside a scroll view, reloadFromLoadedString takes its
// deferred scroll-restoration branch. The restore runs a later main-queue turn,
// so the run loop has to be spun before its effect is visible. This exercises
// the branch a follow-up commit had to fix, end-to-end, without crashing.
- (void)testReloadWithAScrollViewRestoresSelectionAndDoesNotThrow
{
    MPDocument *doc = [[MPDocument alloc] init];
    (void)[self wireScrollableEditorInto:doc];
    self.editor.string = @"# Title\n\nOriginal body text.\n";
    self.editor.selectedRange = NSMakeRange(12, 0);

    doc.loadedString = @"# Title\n\nBody text changed by another app.\n";
    XCTAssertNoThrow([doc reloadFromLoadedString]);
    [self spinRunLoopForInterval:0.05];   // let the deferred scroll block run

    XCTAssertEqual(self.editor.selectedRange.location, 12u,
                   @"The caret must survive a reload even on the scroll-view "
                    "path");
    XCTAssertEqualObjects(self.editor.string,
                          @"# Title\n\nBody text changed by another app.\n",
                          @"The reloaded content must be applied");
}

// The restore is deferred, so a second reload can start before the first's
// block runs. Bumping the generation on each reload lets the earlier block
// bail; here two reloads must leave the generation at 2, so the first block's
// captured value no longer matches and its stale scroll is skipped.
- (void)testASecondReloadSupersedesTheFirstScrollRestore
{
    MPDocument *doc = [[MPDocument alloc] init];
    (void)[self wireScrollableEditorInto:doc];
    self.editor.string = @"first content";

    doc.loadedString = @"second content";
    [doc reloadFromLoadedString];          // schedules restore, generation -> 1
    doc.loadedString = @"third content";
    [doc reloadFromLoadedString];          // schedules restore, generation -> 2

    XCTAssertEqual(doc.externalReloadScrollGeneration, 2u,
                   @"Each reload must advance the scroll-restore generation so "
                    "a superseded restore no-ops instead of applying a stale "
                    "viewport");

    [self spinRunLoopForInterval:0.05];    // drain both blocks; only the last acts
}

#pragma mark - Undo History Across Reload

// The undo and redo stacks hold ranges into the text they were recorded
// against. A reload replaces that text without going through them, so these
// use a document whose nib is loaded: only there does the editor register its
// edits with the document's undo manager.

- (MPDocument *)openDocumentWithContents:(NSString *)contents
{
    // A document that starts in preview mode hides its editor, and a hidden
    // editor is not editable.
    MPPreferences *prefs = [MPPreferences sharedInstance];
    BOOL original = prefs.editorStartInPreviewMode;
    [self addTeardownBlock:^{ prefs.editorStartInPreviewMode = original; }];
    prefs.editorStartInPreviewMode = NO;

    NSURL *url = [self writeTempFileWithContents:contents];
    NSError *error = nil;
    MPDocument *doc = [[MPDocument alloc]
        initWithContentsOfURL:url ofType:@"net.daringfireball.markdown"
                        error:&error];
    XCTAssertNotNil(doc, @"%@", error);
    // Registered after the file's removal, so it runs before it.
    [self addTeardownBlock:^{ [doc close]; }];
    MPLoadDocumentWindow(doc);
    XCTAssertTrue(MPRunLoopUntil(10.0, ^BOOL{
        return [doc.editor.string isEqualToString:contents];
    }), @"Precondition: the editor shows the file's text");
    XCTAssertTrue(doc.editor.isEditable,
                  @"Precondition: the editor accepts typing");
    XCTAssertEqual(doc.editor.undoManager, doc.undoManager,
                   @"Precondition: the editor's edits are recorded in the "
                    "document's undo manager");
    return doc;
}

- (void)type:(NSString *)text at:(NSUInteger)location in:(MPDocument *)doc
{
    doc.editor.selectedRange = NSMakeRange(location, 0);
    [doc.editor insertText:text replacementRange:NSMakeRange(location, 0)];
}

- (void)save:(MPDocument *)doc
{
    __block BOOL finished = NO;
    __block NSError *saveError = nil;
    [doc saveToURL:doc.fileURL ofType:@"net.daringfireball.markdown"
        forSaveOperation:NSSaveOperation
       completionHandler:^(NSError *error) {
        saveError = error;
        finished = YES;
    }];
    XCTAssertTrue(MPRunLoopUntil(10.0, ^BOOL{ return finished; }),
                  @"Precondition: the save finished");
    XCTAssertNil(saveError);
    XCTAssertFalse(doc.isDocumentEdited,
                   @"Precondition: a saved document is clean");
}

// What another application's write looks like to the document: new contents
// with a modification date after the one the document last saw.
- (void)replaceFileOf:(MPDocument *)doc withContents:(NSString *)contents
{
    [self replaceFileOf:doc
               withData:[contents dataUsingEncoding:NSUTF8StringEncoding]];
}

- (void)replaceFileOf:(MPDocument *)doc withData:(NSData *)data
{
    [data writeToURL:doc.fileURL options:NSDataWritingAtomic error:NULL];
    NSDate *later = [doc.fileModificationDate dateByAddingTimeInterval:5.0];
    [[NSFileManager defaultManager]
        setAttributes:@{NSFileModificationDate: later}
         ofItemAtPath:doc.fileURL.path error:NULL];
}

// Undo and Redo as the Edit menu sends them, then the main-queue turn in which
// NSDocument records the change they made, if they made one.
- (void)assertUndo:(BOOL)undo leavesDocument:(MPDocument *)doc
           showing:(NSString *)contents
{
    NSUndoManager *manager = doc.undoManager;
    if (undo)
        XCTAssertNoThrow([manager undo]);
    else
        XCTAssertNoThrow([manager redo]);
    [self spinRunLoopForInterval:0.05];

    XCTAssertEqualObjects(doc.editor.string, contents,
                          @"The reloaded text must be left as it was read");
    XCTAssertFalse(doc.isDocumentEdited,
                   @"A document that matches its file must stay clean");
}

// Type at the end of a long document and save; another application rewrites
// the file shorter; the clean document reloads without asking. The typing was
// recorded at a range past the end of the new text.
- (void)testUndoAfterSilentReloadOfAShorterFileDoesNothing
{
    NSMutableString *original = [NSMutableString string];
    for (NSUInteger i = 0; i < 40; i++)
        [original appendFormat:@"Line %lu of the original document.\n", i];
    MPDocument *doc = [self openDocumentWithContents:original];
    [self type:@"typed at the end" at:original.length in:doc];
    [self save:doc];

    __block NSUInteger promptCount = 0;
    doc.externalChangePromptPresenter = ^(void (^completion)(BOOL)) {
        promptCount++;
        completion(NO);
    };
    NSString *external = @"Short.\n";
    [self replaceFileOf:doc withContents:external];
    doc.isSelfSaving = NO;      // the save's own protection window has passed
    [doc processExternalFileChange];

    XCTAssertEqual(promptCount, 0u,
                   @"Precondition: a clean document reloads without asking");
    XCTAssertEqualObjects(doc.editor.string, external,
                          @"Precondition: the file was reloaded");
    XCTAssertFalse(doc.undoManager.canUndo,
                   @"A reload must leave nothing to undo");
    XCTAssertFalse(doc.undoManager.canRedo,
                   @"A reload must leave nothing to redo");
    [self assertUndo:YES leavesDocument:doc showing:external];
}

// The same, with the typing recorded at a range that still exists in the
// reloaded text: undoing it would delete five characters the other application
// wrote, and mark the document edited.
- (void)testUndoAfterReloadDoesNotEditTheReloadedText
{
    MPDocument *doc = [self openDocumentWithContents:@"0123456789\n"];
    [self type:@"ABCDE" at:3 in:doc];
    [self save:doc];

    NSString *external = @"abcdefghijklmnopqrstuvwxyz\n";
    [self replaceFileOf:doc withContents:external];
    [doc reloadFromDisk];

    XCTAssertEqualObjects(doc.editor.string, external,
                          @"Precondition: the file was reloaded");
    XCTAssertFalse(doc.undoManager.canUndo,
                   @"A reload must leave nothing to undo");
    [self assertUndo:YES leavesDocument:doc showing:external];
}

// Typing that was undone leaves the document clean, so it too reloads without
// asking; Redo would then insert the typed text into the reloaded text.
- (void)testRedoAfterSilentReloadDoesNothing
{
    MPDocument *doc = [self openDocumentWithContents:@"0123456789\n"];
    [self type:@"ABCDE" at:3 in:doc];
    [doc.undoManager undo];
    [self spinRunLoopForInterval:0.05];
    XCTAssertEqualObjects(doc.editor.string, @"0123456789\n",
                          @"Precondition: the typing was undone");
    XCTAssertTrue(doc.undoManager.canRedo,
                  @"Precondition: the typing can be redone");
    XCTAssertFalse(doc.isDocumentEdited,
                   @"Precondition: undoing the only edit leaves the "
                    "document clean");

    __block NSUInteger promptCount = 0;
    doc.externalChangePromptPresenter = ^(void (^completion)(BOOL)) {
        promptCount++;
        completion(NO);
    };
    NSString *external = @"abcdefghijklmnopqrstuvwxyz\n";
    [self replaceFileOf:doc withContents:external];
    [doc processExternalFileChange];

    XCTAssertEqual(promptCount, 0u,
                   @"Precondition: a clean document reloads without asking");
    XCTAssertEqualObjects(doc.editor.string, external,
                          @"Precondition: the file was reloaded");
    XCTAssertFalse(doc.undoManager.canRedo,
                   @"A reload must leave nothing to redo");
    [self assertUndo:NO leavesDocument:doc showing:external];
}

// Choosing Discard at the keep/discard prompt reloads through the same method,
// with the discarded typing still on the undo stack.
- (void)testUndoAfterDiscardingLocalEditsDoesNothing
{
    MPDocument *doc = [self openDocumentWithContents:@"0123456789\n"];
    [self type:@"ABCDE" at:3 in:doc];

    NSString *external = @"abcdefghijklmnopqrstuvwxyz\n";
    [self replaceFileOf:doc withContents:external];
    doc.externalChangePromptPresenter = ^(void (^completion)(BOOL)) {
        completion(YES);                         // user chose "Discard"
    };
    [doc promptForReloadWithExternalChanges];

    XCTAssertEqualObjects(doc.editor.string, external,
                          @"Precondition: the file was reloaded");
    XCTAssertFalse(doc.undoManager.canUndo,
                   @"A reload must leave nothing to undo");
    [self assertUndo:YES leavesDocument:doc showing:external];
}

// Reloading the text the editor already shows keeps the history, which still
// describes that text.
- (void)testReloadOfUnchangedTextKeepsTheUndoHistory
{
    MPDocument *doc = [self openDocumentWithContents:@"0123456789\n"];
    [self type:@"ABCDE" at:3 in:doc];
    [self save:doc];

    NSString *saved = @"012ABCDE3456789\n";
    [self replaceFileOf:doc withContents:saved];
    NSDate *written = [[NSFileManager defaultManager]
        attributesOfItemAtPath:doc.fileURL.path
                         error:NULL][NSFileModificationDate];
    [doc reloadFromDisk];
    XCTAssertEqualObjects(doc.fileModificationDate, written,
                          @"Precondition: the file was reloaded");
    XCTAssertEqualObjects(doc.editor.string, saved);

    XCTAssertTrue(doc.undoManager.canUndo,
                  @"Reloading the same text must keep the undo history");
    [doc.undoManager undo];
    XCTAssertEqualObjects(doc.editor.string, @"0123456789\n",
                          @"Undo must still take the typing back out");
}

// The history a reload starts is a working one: an edit made afterwards is
// recorded as its own step, and undoing it gives back exactly the reloaded
// text.
- (void)testTypingAfterReloadCanBeUndone
{
    MPDocument *doc = [self openDocumentWithContents:@"0123456789"];
    [self type:@"AB" at:10 in:doc];
    [self save:doc];

    // As long as the saved text, so the caret stays where the last typing
    // stopped: the place a typing run would otherwise continue from.
    NSString *external = @"abcdefghijkl";
    [self replaceFileOf:doc withContents:external];
    [doc reloadFromDisk];
    XCTAssertEqualObjects(doc.editor.string, external,
                          @"Precondition: the file was reloaded");
    XCTAssertEqual(doc.editor.selectedRange.location, 12u,
                   @"Precondition: the caret is where the typing stopped");

    [self type:@"C" at:12 in:doc];
    XCTAssertEqualObjects(doc.editor.string, @"abcdefghijklC",
                          @"Precondition: the editor took the typing");
    XCTAssertTrue(doc.undoManager.canUndo,
                  @"Typing after a reload must be undoable");

    [doc.undoManager undo];
    XCTAssertEqualObjects(doc.editor.string, external,
                          @"Undoing it must give back the reloaded text");
    XCTAssertFalse(doc.undoManager.canUndo,
                   @"Nothing from before the reload may remain to undo");
}


#pragma mark - Reload Failure (Issue #716)

// "Café\n" in Latin-1: 0xE9 is not valid UTF-8, so the reload cannot decode it.
- (NSData *)latin1Data
{
    const unsigned char bytes[] = {'C', 'a', 'f', 0xE9, '\n'};
    return [NSData dataWithBytes:bytes length:sizeof bytes];
}

// A clean document whose file is rewritten in another encoding must explain why
// it did not reload, and must reload normally once the file is valid again.
- (void)testNonUTF8ExternalChangeToCleanDocumentIsExplained
{
    MPDocument *doc = [self openDocumentWithContents:@"Original\n"];

    __block NSUInteger promptCount = 0;
    doc.externalChangePromptPresenter = ^(void (^completion)(BOOL)) {
        promptCount++;
        completion(NO);
    };
    __block NSUInteger failureCount = 0;
    __block NSError *explanation = nil;
    doc.externalChangeReloadFailurePresenter = ^(NSError *error) {
        failureCount++;
        explanation = error;
    };

    [self replaceFileOf:doc withData:[self latin1Data]];
    [doc processExternalFileChange];

    XCTAssertEqual(promptCount, 0u, @"A clean document is not prompted");
    XCTAssertEqual(failureCount, 1u,
                   @"A reload that cannot decode the file must be explained");
    XCTAssertEqual(explanation.code, NSFileReadInapplicableStringEncodingError,
                   @"The explanation is the encoding failure");
    XCTAssertTrue([explanation.localizedDescription
                      containsString:doc.fileURL.lastPathComponent],
                  @"The explanation names the file");
    XCTAssertGreaterThan(explanation.localizedRecoverySuggestion.length, 0u,
                         @"The explanation says why");
    XCTAssertEqualObjects(doc.editor.string, @"Original\n",
                          @"The editor keeps the text from before the change");
    XCTAssertFalse(doc.isDocumentEdited);

    [self replaceFileOf:doc withContents:@"Updated\n"];
    [doc processExternalFileChange];

    XCTAssertEqualObjects(doc.editor.string, @"Updated\n",
                          @"A later valid change reloads as usual");
    XCTAssertEqual(failureCount, 1u,
                   @"A successful reload is not explained");
}

// Answering Discard to the keep/discard prompt for a file that cannot be
// decoded explains the failure and leaves the user's edits alone.
- (void)testNonUTF8ExternalChangeAfterDiscardIsExplainedAndKeepsEdits
{
    MPDocument *doc = [self openDocumentWithContents:@"Original\n"];
    [self type:@"ABC" at:0 in:doc];
    NSString *typed = doc.editor.string;
    [doc updateChangeCount:NSChangeDone];
    XCTAssertTrue(doc.isDocumentEdited, @"Precondition: the document is dirty");

    __block NSUInteger promptCount = 0;
    doc.externalChangePromptPresenter = ^(void (^completion)(BOOL)) {
        promptCount++;
        completion(YES);
    };
    __block NSUInteger failureCount = 0;
    __block NSError *explanation = nil;
    doc.externalChangeReloadFailurePresenter = ^(NSError *error) {
        failureCount++;
        explanation = error;
    };

    [self replaceFileOf:doc withData:[self latin1Data]];
    [doc processExternalFileChange];

    XCTAssertEqual(promptCount, 1u, @"A dirty document is prompted");
    XCTAssertEqual(failureCount, 1u,
                   @"Discarding into an undecodable file must be explained");
    XCTAssertEqual(explanation.code, NSFileReadInapplicableStringEncodingError,
                   @"The explanation is the encoding failure");
    XCTAssertEqualObjects(doc.editor.string, typed,
                          @"The user's typed text survives the failed reload");
    XCTAssertTrue(doc.isDocumentEdited);
    [doc updateChangeCount:NSChangeCleared];
}

#pragma mark - Outside Writes Through File Coordination (Issue #800)

// A document as the app has it with Auto Save on: registered as a file
// presenter, so NSDocument itself reacts to coordinated writes.
- (MPRevertSpyDocument *)openAutosavingDocumentWithContents:(NSString *)contents
{
    MPPreferences *prefs = [MPPreferences sharedInstance];
    BOOL autoSave = prefs.editorAutoSave;
    BOOL preview = prefs.editorStartInPreviewMode;
    [self addTeardownBlock:^{
        prefs.editorAutoSave = autoSave;
        prefs.editorStartInPreviewMode = preview;
    }];
    prefs.editorAutoSave = YES;
    prefs.editorStartInPreviewMode = NO;

    NSURL *url = [self writeTempFileWithContents:contents];
    NSError *error = nil;
    MPRevertSpyDocument *doc = [[MPRevertSpyDocument alloc]
        initWithContentsOfURL:url ofType:@"net.daringfireball.markdown"
                        error:&error];
    XCTAssertNotNil(doc, @"%@", error);
    [[NSDocumentController sharedDocumentController] addDocument:doc];
    [self addTeardownBlock:^{
        [doc updateChangeCount:NSChangeCleared];
        [doc close];
    }];
    MPLoadDocumentWindow(doc);
    XCTAssertTrue(MPRunLoopUntil(10.0, ^BOOL{
        return [doc.editor.string isEqualToString:contents];
    }), @"Precondition: the editor shows the file's text");
    doc.externalChangePromptPresenter = ^(void (^completion)(BOOL)) {
        XCTFail(@"These writes must not ask about local changes");
        completion(NO);
    };
    return doc;
}

// Replace the file the way a sync client does. The block runs on the main
// thread after the document has let go of the file and before the write.
- (void)coordinateWriteOf:(NSString *)contents to:(MPDocument *)doc
              beforeWrite:(dispatch_block_t)beforeWrite
{
    NSURL *url = doc.fileURL;
    NSDate *later = [doc.fileModificationDate dateByAddingTimeInterval:5.0];
    __block BOOL finished = NO;
    __block BOOL written = NO;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_DEFAULT, 0), ^{
        NSFileCoordinator *coordinator =
            [[NSFileCoordinator alloc] initWithFilePresenter:nil];
        [coordinator coordinateWritingItemAtURL:url
            options:NSFileCoordinatorWritingForReplacing error:NULL
            byAccessor:^(NSURL *target) {
                if (beforeWrite)
                    dispatch_sync(dispatch_get_main_queue(), beforeWrite);
                written = [contents writeToURL:target atomically:YES
                                      encoding:NSUTF8StringEncoding error:NULL]
                    && [[NSFileManager defaultManager]
                        setAttributes:@{NSFileModificationDate: later}
                         ofItemAtPath:target.path error:NULL];
            }];
        dispatch_async(dispatch_get_main_queue(), ^{ finished = YES; });
    });
    XCTAssertTrue(MPRunLoopUntil(10.0, ^BOOL{ return finished; }));
    XCTAssertTrue(written, @"Precondition: the file was written");
}

- (void)testCoordinatedRewriteOfTheSameBytesKeepsTheUndoHistory
{
    MPRevertSpyDocument *doc =
        [self openAutosavingDocumentWithContents:@"0123456789\n"];
    [self type:@"ABCDE" at:3 in:doc];
    [self save:doc];

    [self coordinateWriteOf:@"012ABCDE3456789\n" to:doc beforeWrite:nil];
    XCTAssertTrue(MPRunLoopUntil(10.0, ^BOOL{ return doc.revertCount > 0; }),
                  @"Precondition: NSDocument answered the write with a revert");

    NSDate *diskDate = [[NSFileManager defaultManager]
        attributesOfItemAtPath:doc.fileURL.path
                         error:NULL][NSFileModificationDate];
    XCTAssertEqualObjects(doc.fileModificationDate, diskDate,
                          @"The next save must not report a conflict");
    XCTAssertTrue(doc.undoManager.canUndo,
                  @"An unchanged file must keep the undo history");
    [doc.undoManager undo];
    XCTAssertEqualObjects(doc.editor.string, @"0123456789\n");
}

- (void)testCoordinatedRewriteOfTheSameBytesKeepsUnsavedTyping
{
    MPRevertSpyDocument *doc =
        [self openAutosavingDocumentWithContents:@"0123456789\n"];

    [self coordinateWriteOf:@"0123456789\n" to:doc beforeWrite:^{
        [self type:@"ABCDE" at:3 in:doc];
        // NSDocument notes the typing in a later event-loop turn than this.
        [doc updateChangeCount:NSChangeDone];
    }];
    XCTAssertTrue(MPRunLoopUntil(10.0, ^BOOL{ return doc.revertCount > 0; }),
                  @"Precondition: NSDocument answered the write with a revert");
    [self spinRunLoopForInterval:0.05];

    XCTAssertEqualObjects(doc.editor.string, @"012ABCDE3456789\n",
                          @"Typing not saved yet must survive");
    XCTAssertTrue(doc.isDocumentEdited);
    [self save:doc];
    XCTAssertEqualObjects([NSString stringWithContentsOfURL:doc.fileURL
        encoding:NSUTF8StringEncoding error:NULL], @"012ABCDE3456789\n");
}

- (void)testCoordinatedWriteOfOtherContentsStillReloads
{
    MPRevertSpyDocument *doc =
        [self openAutosavingDocumentWithContents:@"0123456789\n"];
    [self type:@"ABCDE" at:3 in:doc];
    [self save:doc];

    // The file watcher would reload it too, and hide a skipped revert.
    // A save restarts the watcher in a later main-queue turn, so wait first.
    [self spinRunLoopForInterval:0.05];
    [doc stopFileWatching];
    [self coordinateWriteOf:@"from elsewhere\n" to:doc beforeWrite:nil];
    XCTAssertTrue(MPRunLoopUntil(10.0, ^BOOL{ return doc.revertCount > 0; }),
                  @"Precondition: NSDocument answered the write with a revert");
    XCTAssertEqualObjects(doc.editor.string, @"from elsewhere\n",
                          @"New contents must be shown");
    XCTAssertFalse(doc.undoManager.canUndo);
}

// Reverting unsaved typing leaves the file's bytes as they were last read, so
// the comparison alone would turn the user's own revert into a no-op.
- (void)testRevertWithoutAnOutsideWriteDiscardsUnsavedTyping
{
    MPRevertSpyDocument *doc =
        [self openAutosavingDocumentWithContents:@"0123456789\n"];
    [self type:@"ABCDE" at:3 in:doc];

    NSError *error = nil;
    XCTAssertTrue([doc revertToContentsOfURL:doc.fileURL ofType:doc.fileType
                                       error:&error], @"%@", error);
    XCTAssertEqualObjects(doc.editor.string, @"0123456789\n");
}

// The answer to an outside write is one revert; a later one is the user's.
- (void)testRevertAfterAnOutsideWriteDiscardsUnsavedTyping
{
    MPRevertSpyDocument *doc =
        [self openAutosavingDocumentWithContents:@"0123456789\n"];
    [self coordinateWriteOf:@"0123456789\n" to:doc beforeWrite:nil];
    XCTAssertTrue(MPRunLoopUntil(10.0, ^BOOL{ return doc.revertCount > 0; }),
                  @"Precondition: NSDocument answered the write with a revert");
    [self type:@"ABCDE" at:3 in:doc];

    NSError *error = nil;
    XCTAssertTrue([doc revertToContentsOfURL:doc.fileURL ofType:doc.fileType
                                       error:&error], @"%@", error);
    XCTAssertEqualObjects(doc.editor.string, @"0123456789\n");
}

@end
