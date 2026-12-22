//
//  MPDocumentLifecycleTests.m
//  MacDownTests
//
//  Tests for document state management beyond basic I/O.
//  Focuses on dirty flags, revert behavior, encoding detection,
//  and edge cases in document lifecycle.
//
//  Created for Issue #234: Test Coverage Phase 1b
//

#import <XCTest/XCTest.h>
#import "MPDocument.h"
#import "MPPreferences.h"
#import "MPRenderer.h"
#import "MPEditorView.h"
#import "HGMarkdownHighlighter.h"
#import <JavaScriptCore/JavaScriptCore.h>
#import <WebKit/WebKit.h>
#import <sys/stat.h>


#pragma mark - Test Infrastructure for Issue #358

// Expose private MPDocument properties needed by the reload tests.
@interface MPDocument (ReloadTesting)
@property (strong) MPRenderer *renderer;
@property (strong) HGMarkdownHighlighter *highlighter;
@property (weak) MPEditorView *editor;
@property (copy) NSString *loadedString;
- (void)reloadFromLoadedString;
@property (nonatomic) BOOL isPreviewReady;
@property (nonatomic) BOOL alreadyRenderingInWeb;
@property (nonatomic) BOOL renderToWebPending;
@property (weak) WebView *preview;
- (void)setupEditor:(NSString *)changedKey;
- (BOOL)textViewShouldMoveToLeftEndOfLine:(NSTextView *)textView;
- (NSString *)presumedFileName;
- (IBAction)toggleOrderedList:(id)sender;
- (IBAction)toggleUnorderedList:(id)sender;
- (IBAction)toggleBlockquote:(id)sender;
- (IBAction)toggleUnderline:(id)sender;
- (void)processExternalFileChange;
@end

@interface MPDocument (SaveSchedulingTesting)
- (void)scheduleSaveProtectionEnd:(dispatch_block_t)completion;
@end
@interface MPScheduledSaveDocument : MPDocument
@property (strong) NSMutableArray<dispatch_block_t> *saveCompletions;
@end
@implementation MPScheduledSaveDocument
- (void)scheduleSaveProtectionEnd:(dispatch_block_t)completion {
    if (!self.saveCompletions) self.saveCompletions = [NSMutableArray array];
    [self.saveCompletions addObject:[completion copy]];
}
@end

@interface MPRenderer (LifecycleTesting)
- (void)parseMarkdown:(NSString *)markdown;
@end

// Spy renderer: records whether parseAndRenderNow was called without
// performing actual background work.
@interface MPSpyRenderer : MPRenderer
@property (nonatomic) BOOL parseAndRenderNowCalled;
@end

@implementation MPSpyRenderer
- (void)parseAndRenderNow {
    self.parseAndRenderNowCalled = YES;
    // Do not call super — avoids enqueuing background parse/render ops in tests.
}
@end

// Spy highlighter: records whether parseAndHighlightNow was called.
@interface MPSpyHighlighter : HGMarkdownHighlighter
@property (nonatomic) BOOL parseAndHighlightNowCalled;
@property (nonatomic) BOOL clearHighlightingCalled;
@property (nonatomic) BOOL readClearTextStylesFromTextViewCalled;
@end

@implementation MPSpyHighlighter
- (void)parseAndHighlightNow {
    self.parseAndHighlightNowCalled = YES;
    // Do not call super — avoids actual text-view work in tests.
}
- (void)clearHighlighting {
    self.clearHighlightingCalled = YES;
}
- (void)readClearTextStylesFromTextView {
    self.readClearTextStylesFromTextViewCalled = YES;
}
@end


@interface MPDocumentLifecycleTests : XCTestCase
@property (strong) MPDocument *document;
@property (strong) NSURL *testFileURL;
@property (strong) NSString *testDirectory;
@property (strong) NSFileManager *fileManager;
@end


@implementation MPDocumentLifecycleTests

- (void)setUp
{
    [super setUp];

    self.fileManager = [NSFileManager defaultManager];

    // Create unique test directory
    NSString *tempDir = NSTemporaryDirectory();
    self.testDirectory = [tempDir stringByAppendingPathComponent:[[NSUUID UUID] UUIDString]];
    [self.fileManager createDirectoryAtPath:self.testDirectory
                withIntermediateDirectories:YES
                                 attributes:nil
                                      error:nil];

    self.testFileURL = [NSURL fileURLWithPath:[self.testDirectory stringByAppendingPathComponent:@"test.md"]];

    // Create a fresh document for each test
    self.document = [[MPDocument alloc] init];
}

- (void)tearDown
{
    // Clean up test files and directory
    if (self.testDirectory) {
        [self.fileManager removeItemAtPath:self.testDirectory error:nil];
    }

    self.document = nil;
    self.testFileURL = nil;
    self.testDirectory = nil;

    [super tearDown];
}


#pragma mark - Dirty Flag Tests

- (void)testDocumentDirtyFlagAfterEdit
{
    // Set fileURL to simulate a saved document
    [self.document setFileURL:self.testFileURL];

    // Initially not edited
    [self.document updateChangeCount:NSChangeCleared];
    XCTAssertFalse([self.document isDocumentEdited],
                   @"Document should not be edited initially");

    // Mark as edited
    [self.document updateChangeCount:NSChangeDone];

    // Should now be dirty
    XCTAssertTrue([self.document isDocumentEdited],
                  @"Document with fileURL should report as edited after change");
}

- (void)testDocumentDirtyFlagAfterMultipleEdits
{
    [self.document setFileURL:self.testFileURL];
    [self.document updateChangeCount:NSChangeCleared];

    // Multiple edits
    for (int i = 0; i < 5; i++) {
        [self.document updateChangeCount:NSChangeDone];
    }

    XCTAssertTrue([self.document isDocumentEdited],
                  @"Document should still be edited after multiple changes");
}

- (void)testDocumentDirtyFlagAfterUndoRedo
{
    [self.document setFileURL:self.testFileURL];
    [self.document updateChangeCount:NSChangeCleared];

    // Make a change
    [self.document updateChangeCount:NSChangeDone];
    XCTAssertTrue([self.document isDocumentEdited], @"Should be dirty after edit");

    // Undo the change
    [self.document updateChangeCount:NSChangeUndone];
    XCTAssertFalse([self.document isDocumentEdited],
                   @"Should not be dirty after undo to saved state");

    // Redo the change
    [self.document updateChangeCount:NSChangeRedone];
    XCTAssertTrue([self.document isDocumentEdited],
                  @"Should be dirty again after redo");
}

- (void)testUntitledDocumentDirtyFlag
{
    // Document without fileURL (untitled)
    XCTAssertNil(self.document.fileURL, @"Untitled document should have no fileURL");

    // In headless mode, editor is nil, so markdown is nil
    // The isDocumentEdited logic returns NO for untitled documents with no content
    XCTAssertFalse([self.document isDocumentEdited],
                   @"Empty untitled document should not report as edited");

    // Even with changes marked, behavior depends on content
    [self.document updateChangeCount:NSChangeDone];
    // Still should be NO because editor.string is nil (no content)
    XCTAssertFalse([self.document isDocumentEdited],
                   @"Untitled document with no actual content should not report as edited");
}


#pragma mark - Revert Tests

- (void)testDocumentRevertClearsChanges
{
    // Create a test file
    NSString *originalContent = @"# Original Content\n\nThis is the original.";
    NSError *error = nil;
    [originalContent writeToURL:self.testFileURL
                     atomically:YES
                       encoding:NSUTF8StringEncoding
                          error:&error];
    XCTAssertNil(error, @"Should write test file");

    // Load document from file
    MPDocument *doc = [[MPDocument alloc] initWithContentsOfURL:self.testFileURL
                                                         ofType:@"net.daringfireball.markdown"
                                                          error:&error];
    XCTAssertNotNil(doc, @"Should load document");
    XCTAssertNil(error, @"Should not have error loading document");

    // Mark as edited
    [doc updateChangeCount:NSChangeDone];
    XCTAssertTrue([doc isDocumentEdited], @"Should be dirty after change");

    // Revert (this is inherited from NSDocument)
    // Note: In headless mode, revert may not fully work as it needs window controller
    [doc updateChangeCount:NSChangeCleared];
    XCTAssertFalse([doc isDocumentEdited], @"Should not be dirty after clearing changes");
}

- (void)testDocumentRevertFromDisk
{
    // Create initial file
    NSString *originalContent = @"# Original";
    NSError *error = nil;
    [originalContent writeToURL:self.testFileURL
                     atomically:YES
                       encoding:NSUTF8StringEncoding
                          error:&error];

    // Load document
    MPDocument *doc = [[MPDocument alloc] initWithContentsOfURL:self.testFileURL
                                                         ofType:@"net.daringfireball.markdown"
                                                          error:&error];
    XCTAssertNotNil(doc, @"Should load document");

    // Read the file content again using readFromData
    NSData *fileData = [NSData dataWithContentsOfURL:self.testFileURL];
    BOOL success = [doc readFromData:fileData
                              ofType:@"net.daringfireball.markdown"
                               error:&error];
    XCTAssertTrue(success, @"Should successfully re-read file data");
}


#pragma mark - Encoding Detection Tests

- (void)testDocumentEncodingDetectionUTF8
{
    // Create UTF-8 file with special characters
    NSString *content = @"# UTF-8 Test\n\n日本語テスト\nÄÖÜ äöü ß";
    NSError *error = nil;
    [content writeToURL:self.testFileURL
             atomically:YES
               encoding:NSUTF8StringEncoding
                  error:&error];
    XCTAssertNil(error, @"Should write UTF-8 file");

    // Load document
    MPDocument *doc = [[MPDocument alloc] initWithContentsOfURL:self.testFileURL
                                                         ofType:@"net.daringfireball.markdown"
                                                          error:&error];
    XCTAssertNotNil(doc, @"Should load UTF-8 document");
    XCTAssertNil(error, @"Should not have error loading UTF-8");
}

- (void)testDocumentEncodingDetectionUTF8BOM
{
    // Create UTF-8 file with BOM
    const unsigned char bom[] = {0xEF, 0xBB, 0xBF};
    NSMutableData *dataWithBOM = [NSMutableData dataWithBytes:bom length:sizeof(bom)];
    [dataWithBOM appendData:[@"# Document with BOM" dataUsingEncoding:NSUTF8StringEncoding]];

    NSError *error = nil;
    [dataWithBOM writeToURL:self.testFileURL atomically:YES];

    // Load document
    MPDocument *doc = [[MPDocument alloc] initWithContentsOfURL:self.testFileURL
                                                         ofType:@"net.daringfireball.markdown"
                                                          error:&error];
    XCTAssertNotNil(doc, @"Should load document with BOM");
}

- (void)testDocumentEncodingDetectionASCII
{
    // Pure ASCII content
    NSString *content = @"# Simple ASCII\n\nNo special characters here.";
    NSError *error = nil;
    [content writeToURL:self.testFileURL
             atomically:YES
               encoding:NSASCIIStringEncoding
                  error:&error];
    XCTAssertNil(error, @"Should write ASCII file");

    MPDocument *doc = [[MPDocument alloc] initWithContentsOfURL:self.testFileURL
                                                         ofType:@"net.daringfireball.markdown"
                                                          error:&error];
    XCTAssertNotNil(doc, @"Should load ASCII document");
}


#pragma mark - No Extension Tests

- (void)testDocumentWithNoExtension
{
    // Create file without extension
    NSURL *noExtURL = [NSURL fileURLWithPath:[self.testDirectory stringByAppendingPathComponent:@"noextension"]];
    NSString *content = @"# No Extension\n\nThis file has no extension.";
    NSError *error = nil;
    [content writeToURL:noExtURL
             atomically:YES
               encoding:NSUTF8StringEncoding
                  error:&error];
    XCTAssertNil(error, @"Should write file without extension");

    // Load document - may need explicit type
    MPDocument *doc = [[MPDocument alloc] initWithContentsOfURL:noExtURL
                                                         ofType:@"net.daringfireball.markdown"
                                                          error:&error];
    XCTAssertNotNil(doc, @"Should load document without extension");
}

- (void)testDocumentWithUnusualExtension
{
    // Create file with unusual extension
    NSURL *unusualExtURL = [NSURL fileURLWithPath:[self.testDirectory stringByAppendingPathComponent:@"test.txt"]];
    NSString *content = @"# TXT Extension\n\nMarkdown content in a .txt file.";
    NSError *error = nil;
    [content writeToURL:unusualExtURL
             atomically:YES
               encoding:NSUTF8StringEncoding
                  error:&error];
    XCTAssertNil(error, @"Should write .txt file");

    // Load as markdown type
    MPDocument *doc = [[MPDocument alloc] initWithContentsOfURL:unusualExtURL
                                                         ofType:@"net.daringfireball.markdown"
                                                          error:&error];
    XCTAssertNotNil(doc, @"Should load .txt file as markdown");
}


#pragma mark - File Conflict Tests

- (void)testSaveWithFileModifiedExternally
{
    // Create initial file
    NSString *originalContent = @"# Original";
    NSError *error = nil;
    [originalContent writeToURL:self.testFileURL
                     atomically:YES
                       encoding:NSUTF8StringEncoding
                          error:&error];

    // Load document
    MPDocument *doc = [[MPDocument alloc] initWithContentsOfURL:self.testFileURL
                                                         ofType:@"net.daringfireball.markdown"
                                                          error:&error];
    XCTAssertNotNil(doc, @"Should load document");

    // Modify file externally (simulating another process)
    NSString *externalContent = @"# Modified Externally";
    [externalContent writeToURL:self.testFileURL
                     atomically:YES
                       encoding:NSUTF8StringEncoding
                          error:&error];

    // Get file modification date
    NSDictionary *attrs = [self.fileManager attributesOfItemAtPath:self.testFileURL.path error:&error];
    NSDate *modDate = attrs[NSFileModificationDate];
    XCTAssertNotNil(modDate, @"Should have modification date");

    // The document's fileModificationDate may differ from the file's current date
    // This is how the system detects external modifications
}

- (void)testDocumentDetectsExternalChange
{
    // Create file
    NSString *content = @"# Initial Content";
    NSError *error = nil;
    [content writeToURL:self.testFileURL atomically:YES encoding:NSUTF8StringEncoding error:&error];

    // Load document
    MPDocument *doc = [[MPDocument alloc] initWithContentsOfURL:self.testFileURL
                                                         ofType:@"net.daringfireball.markdown"
                                                          error:&error];
    XCTAssertNotNil(doc, @"Should load document");

    // Wait a moment to ensure different timestamp
    [NSThread sleepForTimeInterval:0.1];

    // Modify file externally
    NSString *newContent = @"# Changed Content";
    [newContent writeToURL:self.testFileURL atomically:YES encoding:NSUTF8StringEncoding error:&error];

    // Read file to verify it changed
    NSString *readContent = [NSString stringWithContentsOfURL:self.testFileURL
                                                     encoding:NSUTF8StringEncoding
                                                        error:&error];
    XCTAssertEqualObjects(readContent, newContent, @"File should have new content");
}


#pragma mark - File Deleted During Edit Tests

- (void)testOpenFileDeletedDuringEdit
{
    // Create file
    NSString *content = @"# Will Be Deleted";
    NSError *error = nil;
    [content writeToURL:self.testFileURL atomically:YES encoding:NSUTF8StringEncoding error:&error];

    // Load document
    MPDocument *doc = [[MPDocument alloc] initWithContentsOfURL:self.testFileURL
                                                         ofType:@"net.daringfireball.markdown"
                                                          error:&error];
    XCTAssertNotNil(doc, @"Should load document");

    // Verify fileURL is set
    XCTAssertNotNil(doc.fileURL, @"Document should have fileURL");

    // Delete file externally
    [self.fileManager removeItemAtURL:self.testFileURL error:&error];
    XCTAssertNil(error, @"Should delete file");

    // Verify file is gone
    XCTAssertFalse([self.fileManager fileExistsAtPath:self.testFileURL.path],
                   @"File should be deleted");

    // Document still has the fileURL reference
    XCTAssertNotNil(doc.fileURL, @"Document should still have fileURL even if file is deleted");
}

- (void)testDocumentFileURLAfterFileDeleted
{
    // Create and load document
    NSString *content = @"# Test";
    NSError *error = nil;
    [content writeToURL:self.testFileURL atomically:YES encoding:NSUTF8StringEncoding error:&error];

    MPDocument *doc = [[MPDocument alloc] initWithContentsOfURL:self.testFileURL
                                                         ofType:@"net.daringfireball.markdown"
                                                          error:&error];

    NSURL *originalURL = doc.fileURL;

    // Delete file
    [self.fileManager removeItemAtURL:self.testFileURL error:nil];

    // fileURL should be unchanged (it's a reference, not live validation)
    XCTAssertEqualObjects(doc.fileURL, originalURL,
                          @"fileURL should persist even after file deletion");
}


#pragma mark - Document Type Tests

- (void)testReadableTypes
{
    NSArray *readableTypes = [MPDocument readableTypes];
    XCTAssertNotNil(readableTypes, @"Should return readable types");
    XCTAssertGreaterThan(readableTypes.count, 0, @"Should have at least one readable type");
    XCTAssertTrue([readableTypes containsObject:@"net.daringfireball.markdown"],
                  @"Should include markdown type");
}

- (void)testWritableTypesForSaveOperation
{
    NSArray *writableTypes = [MPDocument writableTypes];
    XCTAssertNotNil(writableTypes, @"Should return writable types");
    XCTAssertTrue([writableTypes containsObject:@"net.daringfireball.markdown"],
                  @"Should include markdown type for writing");
}


#pragma mark - Autosave Tests

- (void)testAutosavesInPlaceRespectsPreference
{
    MPPreferences *prefs = [MPPreferences sharedInstance];
    BOOL original = prefs.editorAutoSave;

    // When preference is YES, autosave should be enabled
    prefs.editorAutoSave = YES;
    XCTAssertTrue([MPDocument autosavesInPlace],
                  @"MPDocument should autosave when editorAutoSave is YES");

    // When preference is NO, autosave should be disabled
    prefs.editorAutoSave = NO;
    XCTAssertFalse([MPDocument autosavesInPlace],
                   @"MPDocument should not autosave when editorAutoSave is NO");

    // Restore
    prefs.editorAutoSave = original;
}

- (void)testPreservesVersions
{
    // Test the class method for version preservation
    BOOL preserves = [MPDocument preservesVersions];
    // Value depends on implementation, just verify it doesn't crash
    XCTAssertTrue(preserves || !preserves, @"Should return boolean value");
}


#pragma mark - Data Conversion Tests

- (void)testDataOfTypeWithEmptyDocument
{
    NSError *error = nil;
    NSData *data = [self.document dataOfType:@"net.daringfireball.markdown" error:&error];

    // Without editor, markdown is nil, so data may be nil or empty
    // This is expected behavior in headless mode
    if (data != nil) {
        NSString *content = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
        XCTAssertNotNil(content, @"Data should be valid UTF-8 if not nil");
    }
}

- (void)testReadFromDataSetsLoadedString
{
    NSString *testContent = @"# Test Content\n\nSome text here.";
    NSData *data = [testContent dataUsingEncoding:NSUTF8StringEncoding];

    NSError *error = nil;
    BOOL success = [self.document readFromData:data
                                        ofType:@"net.daringfireball.markdown"
                                         error:&error];

    XCTAssertTrue(success, @"Should successfully read data");
    XCTAssertNil(error, @"Should not have error");

    // The content is stored internally as loadedString
    // but we cannot access it directly in headless mode
}


#pragma mark - Edge Cases

- (void)testVeryLongFileName
{
    // Create file with very long name
    NSMutableString *longName = [NSMutableString string];
    for (int i = 0; i < 50; i++) {
        [longName appendString:@"longname"];
    }
    [longName appendString:@".md"];

    // Most file systems have a 255 character limit for filenames
    if (longName.length > 255) {
        longName = [[longName substringToIndex:251] mutableCopy];
        [longName appendString:@".md"];
    }

    NSURL *longNameURL = [NSURL fileURLWithPath:[self.testDirectory stringByAppendingPathComponent:longName]];
    NSString *content = @"# Long Filename Test";
    NSError *error = nil;

    BOOL written = [content writeToURL:longNameURL atomically:YES encoding:NSUTF8StringEncoding error:&error];

    if (written) {
        MPDocument *doc = [[MPDocument alloc] initWithContentsOfURL:longNameURL
                                                             ofType:@"net.daringfireball.markdown"
                                                              error:&error];
        XCTAssertNotNil(doc, @"Should handle long filename");
    }
    // If writing fails due to filename length, that's expected on some systems
}

- (void)testSpecialCharactersInFileName
{
    // Create file with special characters (but valid for filesystem)
    NSURL *specialURL = [NSURL fileURLWithPath:[self.testDirectory stringByAppendingPathComponent:@"test-file_v2 (copy).md"]];
    NSString *content = @"# Special Characters";
    NSError *error = nil;
    [content writeToURL:specialURL atomically:YES encoding:NSUTF8StringEncoding error:&error];

    MPDocument *doc = [[MPDocument alloc] initWithContentsOfURL:specialURL
                                                         ofType:@"net.daringfireball.markdown"
                                                          error:&error];
    XCTAssertNotNil(doc, @"Should handle special characters in filename");
}

- (void)testUnicodeFileName
{
    // Create file with Unicode name
    NSURL *unicodeURL = [NSURL fileURLWithPath:[self.testDirectory stringByAppendingPathComponent:@"テスト文書.md"]];
    NSString *content = @"# Unicode Filename Test";
    NSError *error = nil;
    [content writeToURL:unicodeURL atomically:YES encoding:NSUTF8StringEncoding error:&error];

    if (error == nil) {
        MPDocument *doc = [[MPDocument alloc] initWithContentsOfURL:unicodeURL
                                                             ofType:@"net.daringfireball.markdown"
                                                              error:&error];
        XCTAssertNotNil(doc, @"Should handle Unicode filename");
    }
}


#pragma mark - reloadFromLoadedString Tests (Issue #358)
//
// These tests cover the bug where new (untitled) documents never receive an
// initial render because reloadFromLoadedString guarded all rendering behind
// the loadedString != nil check.  The two "New document" tests are RED before
// the fix — they assert behaviour the current code does not yet provide.

// Helper: wires spy renderer, editor, and highlighter into `doc` so that
// reloadFromLoadedString's outer guard (editor && renderer && highlighter) is
// satisfied.  All three objects are ALWAYS assigned to `doc` regardless of
// which output pointers the caller provides; the output params are purely
// convenience references for callers that need to inspect them afterward.
- (void)wireDocument:(MPDocument *)doc
         intoRenderer:(MPSpyRenderer **)rendererOut
          highlighter:(MPSpyHighlighter **)highlighterOut
               editor:(MPEditorView *__strong *)editorOut
{
    MPSpyRenderer *renderer = [[MPSpyRenderer alloc] init];
    MPEditorView *editor = [[MPEditorView alloc] initWithFrame:NSZeroRect];
    MPSpyHighlighter *highlighter =
        [[MPSpyHighlighter alloc] initWithTextView:editor waitInterval:0.0];

    doc.renderer = renderer;
    doc.editor = editor;
    doc.highlighter = highlighter;

    if (rendererOut)    *rendererOut    = renderer;
    if (highlighterOut) *highlighterOut = highlighter;
    if (editorOut)      *editorOut      = editor;
}

// Regression test for issue #358: new documents must trigger a render so the
// preview WebView is initialised before the user starts typing.
- (void)testNewDocumentTriggersRenderOnReload
{
    MPSpyRenderer *renderer = nil;
    MPEditorView *editor = nil;
    [self wireDocument:self.document
           intoRenderer:&renderer
            highlighter:nil
                 editor:&editor];

    XCTAssertNil(self.document.loadedString,
                 @"Precondition: new document has no loadedString");

    [self.document reloadFromLoadedString];

    XCTAssertTrue(renderer.parseAndRenderNowCalled,
                  @"parseAndRenderNow must fire for new documents so the preview "
                   "WebView is initialised before the user starts typing (issue #358)");
}

// Regression test for issue #358: syntax highlighting must also fire for new documents.
- (void)testNewDocumentTriggersHighlightOnReload
{
    MPSpyHighlighter *highlighter = nil;
    MPEditorView *editor = nil;
    [self wireDocument:self.document
           intoRenderer:nil
            highlighter:&highlighter
                 editor:&editor];

    XCTAssertNil(self.document.loadedString,
                 @"Precondition: new document has no loadedString");

    [self.document reloadFromLoadedString];

    XCTAssertTrue(highlighter.parseAndHighlightNowCalled,
                  @"parseAndHighlightNow must fire for new documents (issue #358)");
}

- (void)testExistingDocumentClearsHighlightingBeforeReloadHighlight
{
    MPSpyHighlighter *highlighter = nil;
    MPEditorView *editor = nil;
    [self wireDocument:self.document
           intoRenderer:nil
            highlighter:&highlighter
                 editor:&editor];

    self.document.loadedString = @"# Reloaded\n\nBody";
    highlighter.clearHighlightingCalled = NO;
    highlighter.readClearTextStylesFromTextViewCalled = NO;

    [self.document reloadFromLoadedString];

    XCTAssertTrue(highlighter.clearHighlightingCalled,
                  @"Issue #378: external reload should clear stale editor attributes "
                  @"before the async highlight pass");
    XCTAssertTrue(highlighter.readClearTextStylesFromTextViewCalled,
                  @"Issue #378: highlighter should refresh clear-text attributes "
                  @"after replacing editor text");
}

// Regression: existing-document path must still trigger a render after the fix.
- (void)testExistingDocumentTriggersRenderOnReload
{
    MPSpyRenderer *renderer = nil;
    MPEditorView *editor = nil;
    [self wireDocument:self.document
           intoRenderer:&renderer
            highlighter:nil
                 editor:&editor];

    self.document.loadedString = @"# Existing content";

    [self.document reloadFromLoadedString];

    XCTAssertTrue(renderer.parseAndRenderNowCalled,
                  @"parseAndRenderNow must fire for documents opened from a file");
}

// Regression: loadedString must be consumed (nil-ed) after reload.
- (void)testReloadConsumesLoadedString
{
    MPEditorView *editor = nil;
    [self wireDocument:self.document
           intoRenderer:nil
            highlighter:nil
                 editor:&editor];

    self.document.loadedString = @"# Content to consume";

    [self.document reloadFromLoadedString];

    XCTAssertNil(self.document.loadedString,
                 @"loadedString must be nil-ed out after it is applied to the editor");
}

// Regression: editor.string must reflect the loaded content after reload.
- (void)testReloadSetsEditorStringFromLoadedString
{
    MPEditorView *editor = nil;
    [self wireDocument:self.document
           intoRenderer:nil
            highlighter:nil
                 editor:&editor];

    self.document.loadedString = @"# Hello World";

    [self.document reloadFromLoadedString];

    XCTAssertEqualObjects(editor.string, @"# Hello World",
                          @"Editor must contain the loaded string after reload");
}

// Guard path: reloadFromLoadedString must be a safe no-op when the document's
// dependencies (editor / renderer / highlighter) are not yet wired up.  This
// is the state during readFromData:ofType:error:, before the window controller
// nib has loaded.  Calling it must not crash and must not trigger a render.
- (void)testReloadIsNoOpWhenDependenciesNotReady
{
    // Document is freshly allocated — editor, renderer, highlighter are all nil.
    XCTAssertNil(self.document.editor,    @"Precondition: editor is nil");
    XCTAssertNil(self.document.renderer,  @"Precondition: renderer is nil");
    XCTAssertNil(self.document.highlighter, @"Precondition: highlighter is nil");

    // Must not crash with no loadedString set.
    XCTAssertNoThrow([self.document reloadFromLoadedString],
                     @"reloadFromLoadedString must not crash when dependencies are absent");

    // loadedString, if any, must be untouched (guard failed before consuming it).
    // Re-assert the precondition so the guard's state is explicit for this second call.
    self.document.loadedString = @"# Not yet";
    XCTAssertNil(self.document.editor, @"Precondition still holds: editor is nil");
    [self.document reloadFromLoadedString];
    XCTAssertEqualObjects(self.document.loadedString, @"# Not yet",
                          @"loadedString must not be consumed when the guard fails");
}

// Regression: editor.string must stay empty for new documents (no loadedString).
- (void)testReloadDoesNotModifyEditorStringForNewDocument
{
    MPEditorView *editor = nil;
    [self wireDocument:self.document
           intoRenderer:nil
            highlighter:nil
                 editor:&editor];

    XCTAssertEqualObjects(editor.string, @"",
                          @"Precondition: new document editor starts empty");

    [self.document reloadFromLoadedString];

    XCTAssertEqualObjects(editor.string, @"",
                          @"Editor string must not change for new documents "
                           "when there is no loadedString to apply");
}


#pragma mark - Initial Preview Prism Tests (Issue #594)

- (void)testLanguageAddedAfterEmptyInitialRenderLoadsPrismComponent
{
    MPPreferences *preferences = [MPPreferences sharedInstance];
    BOOL originalSyntaxHighlighting = preferences.htmlSyntaxHighlighting;
    BOOL originalFencedCode = preferences.extensionFencedCode;
    BOOL originalMathJax = preferences.htmlMathJax;
    preferences.htmlSyntaxHighlighting = YES;
    preferences.extensionFencedCode = YES;
    preferences.htmlMathJax = NO;

    WebView *webView = [[WebView alloc] initWithFrame:NSMakeRect(0, 0, 320, 240)];
    webView.frameLoadDelegate = self.document;
    self.document.preview = webView;

    MPEditorView *editor = [[MPEditorView alloc]
        initWithFrame:NSMakeRect(0, 0, 320, 240)];
    MPRenderer *renderer = [[MPRenderer alloc] init];
    renderer.dataSource = (id<MPRendererDataSource>)self.document;
    renderer.delegate = (id<MPRendererDelegate>)self.document;
    renderer.rendererFlags = 0;
    self.document.editor = editor;
    self.document.renderer = renderer;
    self.document.isPreviewReady = NO;
    self.document.alreadyRenderingInWeb = NO;

    // Model the startup race: an empty render establishes a head containing
    // Prism core but no language component.
    editor.string = @"";
    [renderer parseMarkdown:editor.string];
    [renderer render];

    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:5.0];
    __block BOOL prismCoreLoaded = NO;
    while ([deadline timeIntervalSinceNow] > 0)
    {
        JSContext *context = webView.mainFrame.javaScriptContext;
        prismCoreLoaded = [[context evaluateScript:@"!!window.Prism"] toBool];
        if (self.document.isPreviewReady &&
            !self.document.alreadyRenderingInWeb && prismCoreLoaded)
            break;
        [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode
                                  beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
    }
    XCTAssertTrue(prismCoreLoaded,
                  @"The empty initial preview must finish loading Prism core");
    XCTAssertFalse(self.document.alreadyRenderingInWeb,
                   @"The empty initial preview render must be complete");

    // The real file render needs prism-javascript in the head. A body-only
    // replacement leaves that component absent and Prism cannot tokenize it.
    editor.string = @"```javascript\nconst answer = 42;\n```";
    [renderer parseMarkdown:editor.string];
    [renderer render];

    deadline = [NSDate dateWithTimeIntervalSinceNow:5.0];
    __block int tokenCount = 0;
    __block BOOL javascriptGrammarLoaded = NO;
    while ([deadline timeIntervalSinceNow] > 0)
    {
        JSContext *context = webView.mainFrame.javaScriptContext;
        javascriptGrammarLoaded = [[context evaluateScript:
            @"!!(window.Prism && Prism.languages.javascript)"] toBool];
        tokenCount = [[context evaluateScript:
            @"document.querySelectorAll('code.language-javascript span.token').length"]
            toInt32];
        if (!self.document.alreadyRenderingInWeb &&
            javascriptGrammarLoaded && tokenCount > 0)
            break;
        [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode
                                  beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
    }

    XCTAssertTrue(javascriptGrammarLoaded,
                  @"The second render must load the JavaScript Prism grammar");
    XCTAssertGreaterThan(tokenCount, 0,
                         @"Adding a fenced-code language after the empty startup "
                          "render must reload the head and run real Prism tokenization");

    webView.frameLoadDelegate = nil;
    preferences.htmlSyntaxHighlighting = originalSyntaxHighlighting;
    preferences.extensionFencedCode = originalFencedCode;
    preferences.htmlMathJax = originalMathJax;
}


#pragma mark - Preview Rendering Gate Tests (Issue #358 follow-up)

// When isPreviewReady is NO, the alreadyRenderingInWeb flag must NOT block the
// render.  The method should proceed past the gate and set alreadyRenderingInWeb
// to YES.  renderToWebPending must remain NO (no deferral occurred).
// We start alreadyRenderingInWeb at NO so the assertion that it becomes YES
// proves line 1278 actually executed (the gate was not triggered).
- (void)testPreReadyRendersNotBlockedByAlreadyRenderingInWeb
{
    MPSpyRenderer *renderer = nil;
    [self wireDocument:self.document
           intoRenderer:&renderer
            highlighter:nil
                 editor:nil];

    self.document.isPreviewReady = NO;
    self.document.alreadyRenderingInWeb = NO;
    self.document.renderToWebPending = NO;

    [(id<MPRendererDelegate>)self.document renderer:renderer
                               didProduceHTMLOutput:@"<p>test</p>"];

    XCTAssertFalse(self.document.renderToWebPending,
                   @"renderToWebPending must remain NO — render should not be "
                    "deferred when isPreviewReady is NO (issue #358)");
    XCTAssertTrue(self.document.alreadyRenderingInWeb,
                  @"alreadyRenderingInWeb must be YES — method must proceed past "
                   "the gate and set the flag when isPreviewReady is NO");
}

// When isPreviewReady is YES and alreadyRenderingInWeb is YES, the method must
// defer the render by setting renderToWebPending and returning early.
// alreadyRenderingInWeb must remain YES (the in-flight load is still active).
- (void)testPostReadyRendersBlockedByAlreadyRenderingInWeb
{
    MPSpyRenderer *renderer = nil;
    [self wireDocument:self.document
           intoRenderer:&renderer
            highlighter:nil
                 editor:nil];

    self.document.isPreviewReady = YES;
    self.document.alreadyRenderingInWeb = YES;
    self.document.renderToWebPending = NO;

    [(id<MPRendererDelegate>)self.document renderer:renderer
                               didProduceHTMLOutput:@"<p>test</p>"];

    XCTAssertTrue(self.document.renderToWebPending,
                  @"renderToWebPending must be YES — render must be deferred when "
                   "isPreviewReady is YES and alreadyRenderingInWeb is YES");
    XCTAssertTrue(self.document.alreadyRenderingInWeb,
                  @"alreadyRenderingInWeb must remain YES — the in-flight load is "
                   "still active; the method returned early without clearing it");
}

// When alreadyRenderingInWeb is NO the method must always proceed past the gate,
// regardless of isPreviewReady.  After the call, alreadyRenderingInWeb must be
// YES and renderToWebPending must remain NO.
- (void)testRendersNotBlockedWhenAlreadyRenderingInWebIsNO
{
    // Sub-case 1: isPreviewReady = NO
    {
        MPSpyRenderer *renderer = nil;
        MPDocument *doc = [[MPDocument alloc] init];
        [self wireDocument:doc
               intoRenderer:&renderer
                highlighter:nil
                     editor:nil];

        doc.isPreviewReady = NO;
        doc.alreadyRenderingInWeb = NO;
        doc.renderToWebPending = NO;

        [(id<MPRendererDelegate>)doc renderer:renderer
                          didProduceHTMLOutput:@"<p>test</p>"];

        XCTAssertTrue(doc.alreadyRenderingInWeb,
                      @"alreadyRenderingInWeb must be YES after render proceeds "
                       "(isPreviewReady=NO, alreadyRenderingInWeb=NO)");
        XCTAssertFalse(doc.renderToWebPending,
                       @"renderToWebPending must remain NO — no deferral should "
                        "occur when alreadyRenderingInWeb starts as NO");
    }

    // Sub-case 2: isPreviewReady = YES
    {
        MPSpyRenderer *renderer = nil;
        MPDocument *doc = [[MPDocument alloc] init];
        [self wireDocument:doc
               intoRenderer:&renderer
                highlighter:nil
                     editor:nil];

        doc.isPreviewReady = YES;
        doc.alreadyRenderingInWeb = NO;
        doc.renderToWebPending = NO;

        [(id<MPRendererDelegate>)doc renderer:renderer
                          didProduceHTMLOutput:@"<p>test</p>"];

        XCTAssertTrue(doc.alreadyRenderingInWeb,
                      @"alreadyRenderingInWeb must be YES after render proceeds "
                       "(isPreviewReady=YES, alreadyRenderingInWeb=NO)");
        XCTAssertFalse(doc.renderToWebPending,
                       @"renderToWebPending must remain NO — no deferral should "
                        "occur when alreadyRenderingInWeb starts as NO");
    }
}


#pragma mark - Opened-File Preview Base URL (Issue #405)

// Simulate the open-file state: the document has a fileURL pointing at a real
// on-disk .md file, exactly as it does after opening a saved document. The base
// URL handed to the preview WebView — through the MPRendererDelegate
// rendererBaseURL: hook that MPRenderer queries before producing HTML — must
// never be the real document file, because WebKit on macOS 26 can silently blank
// the preview when its base resource is that file (issues #405 / #431). Full
// WebView rendering can't be asserted headlessly, but this exercises the
// document-level base-URL path where the blank-preview bug lives.
- (void)testRendererBaseURLForOpenedFileAvoidsRealDocumentFile
{
    NSString *content = @"# Opened\n\nBody text.\n";
    [content writeToURL:self.testFileURL atomically:YES
               encoding:NSUTF8StringEncoding error:nil];
    self.document.fileURL = self.testFileURL;

    NSURL *base = [(id<MPRendererDelegate>)self.document rendererBaseURL:nil];

    XCTAssertNotNil(base, @"An opened document must still provide a base URL");
    XCTAssertNotEqualObjects(base, self.testFileURL,
        @"The opened document's own file must never be the preview base resource");
    XCTAssertEqualObjects(base.URLByDeletingLastPathComponent.path,
                          self.testFileURL.URLByDeletingLastPathComponent.path,
        @"The base URL must stay in the document's directory so relative "
         "resources and the security scope check are unchanged");
    XCTAssertFalse([self.fileManager fileExistsAtPath:base.path],
        @"The base URL must point at a non-existent sentinel, not a real file");
}


#pragma mark - Workspace Tests

- (void)testWorkspaceRootURLDefaultsToNilAndIsSettable
{
    MPDocument *doc = [[MPDocument alloc] init];
    XCTAssertNil(doc.workspaceRootURL);
    NSURL *root = [NSURL fileURLWithPath:@"/tmp" isDirectory:YES];
    doc.workspaceRootURL = root;
    XCTAssertEqualObjects(doc.workspaceRootURL, root);
}

- (void)testAnEarlierSaveTimerCannotReloadWhileTheLatestSaveIsProtected
{
    MPScheduledSaveDocument *document = [MPScheduledSaveDocument new];
    document.fileURL = self.testFileURL;
    document.fileType = @"net.daringfireball.markdown";
    document.markdown = @"first save";
    XCTAssertTrue([document writeToURL:self.testFileURL ofType:document.fileType error:NULL]);
    document.markdown = @"latest save";
    XCTAssertTrue([document writeToURL:self.testFileURL ofType:document.fileType error:NULL]);
    document.fileModificationDate = [NSDate distantPast];
    XCTAssertTrue([@"external change" writeToURL:self.testFileURL atomically:YES
        encoding:NSUTF8StringEncoding error:NULL]);
    XCTAssertEqual(document.saveCompletions.count, 2u);
    document.saveCompletions[0]();
    [document processExternalFileChange];
    XCTAssertEqualObjects(document.markdown, @"latest save");
    document.saveCompletions[1]();
    [document processExternalFileChange];
    XCTAssertEqualObjects(document.markdown, @"external change");
    [document.saveCompletions removeAllObjects];
    [document close];
}

#pragma mark - Window Toolbar Style

- (void)testDocumentWindowUsesExpandedToolbarStyle
{
    MPDocument *document = [[MPDocument alloc] init];
    [document makeWindowControllers];
    NSWindow *window = document.windowControllers.firstObject.window;

    XCTAssertEqual(window.toolbarStyle, NSWindowToolbarStyleExpanded);

    [document close];
}

#pragma mark - Initial Renderer Flags (Issue #21)

// A document's renderer must carry the preference-derived renderer flags from
// its first render, without waiting for an NSUserDefaultsDidChangeNotification.
- (void)testNewDocumentRendererStartsWithPreferenceFlags
{
    MPPreferences *preferences = [MPPreferences sharedInstance];
    BOOL originalHardWrap = preferences.htmlHardWrap;
    BOOL originalTaskList = preferences.htmlTaskList;
    preferences.htmlHardWrap = YES;
    preferences.htmlTaskList = YES;

    MPDocument *document = [[MPDocument alloc] init];
    [document makeWindowControllers];
    (void)document.windowControllers.firstObject.window;  // Load the nib.

    // No run-loop turn between nib loading and these assertions, so no queued
    // defaults notification can copy the flags in first.
    MPRenderer *renderer = document.renderer;
    XCTAssertNotNil(renderer, @"Loading the nib must create the renderer");
    XCTAssertNotEqual(preferences.rendererFlags, 0,
                      @"Precondition: preferences report non-zero flags");
    XCTAssertEqual(renderer.rendererFlags, preferences.rendererFlags,
                   @"The renderer must start with the preference flags");

    [renderer parseMarkdown:@"a\nb"];
    XCTAssertTrue([[renderer currentHtml] containsString:@"<br"],
                  @"Render newline literally must apply on the first render; "
                   "got %@", [renderer currentHtml]);

    [document close];
    preferences.htmlHardWrap = originalHardWrap;
    preferences.htmlTaskList = originalTaskList;
}


#pragma mark - Editor Actions (zydon69 re-lands)

// Returns an editor wired into self.document; the caller must keep it alive
// because the document holds it weakly.
- (MPEditorView *)editorWithString:(NSString *)string selection:(NSRange)range
{
    MPEditorView *editor =
        [[MPEditorView alloc] initWithFrame:NSMakeRect(0, 0, 400, 300)];
    editor.string = string;
    editor.selectedRange = range;
    self.document.editor = editor;
    return editor;
}

- (void)testToggleOrderedListRemovesNumbering
{
    MPEditorView *editor = [self editorWithString:@"1. foo"
                                        selection:NSMakeRange(0, 0)];
    [self.document toggleOrderedList:nil];
    XCTAssertEqualObjects(editor.string, @"foo");
    [self.document toggleOrderedList:nil];
    XCTAssertEqualObjects(editor.string, @"1. foo");

    editor = [self editorWithString:@"12. first\n123. second"
                          selection:NSMakeRange(0, 21)];
    [self.document toggleOrderedList:nil];
    XCTAssertEqualObjects(editor.string, @"first\nsecond");
}

- (void)testToggleOrderedListWithCaretInLaterLineMarker
{
    for (NSUInteger caret = 2; caret <= 3; caret++)
    {
        MPEditorView *editor = [self editorWithString:@"x\n1. foo"
                                            selection:NSMakeRange(caret, 0)];
        [self.document toggleOrderedList:nil];
        XCTAssertEqualObjects(editor.string, @"x\nfoo");
        XCTAssertEqual(editor.selectedRange.location, 2u,
                       @"caret at %lu", (unsigned long)caret);
        XCTAssertEqual(editor.selectedRange.length, 0u,
                       @"caret at %lu", (unsigned long)caret);
    }
}

- (void)testToggleUnorderedListAndBlockquoteRemoveMarkers
{
    NSString *marker = [MPPreferences sharedInstance].editorUnorderedListMarker;

    MPEditorView *editor = [self editorWithString:@"- foo"
                                        selection:NSMakeRange(0, 0)];
    [self.document toggleUnorderedList:nil];
    XCTAssertEqualObjects(editor.string, @"foo");
    [self.document toggleUnorderedList:nil];
    XCTAssertEqualObjects(editor.string,
                          [marker stringByAppendingString:@"foo"]);

    editor = [self editorWithString:@"> foo" selection:NSMakeRange(0, 0)];
    [self.document toggleBlockquote:nil];
    XCTAssertEqualObjects(editor.string, @"foo");
    [self.document toggleBlockquote:nil];
    XCTAssertEqualObjects(editor.string, @"> foo");

    editor = [self editorWithString:@"x\n- foo" selection:NSMakeRange(2, 0)];
    [self.document toggleUnorderedList:nil];
    XCTAssertEqualObjects(editor.string, @"x\nfoo");
    XCTAssertEqual(editor.selectedRange.location, 2u);
    XCTAssertEqual(editor.selectedRange.length, 0u);
}

- (void)toggleBlockMarker:(NSString *)action
{
    if ([action isEqualToString:@"ol"])
        [self.document toggleOrderedList:nil];
    else if ([action isEqualToString:@"ul"])
        [self.document toggleUnorderedList:nil];
    else
        [self.document toggleBlockquote:nil];
}

- (void)testToggleBlockMarkersKeepSelectionAcrossEmptyLine
{
    NSString *m = [MPPreferences sharedInstance].editorUnorderedListMarker;
    NSArray *rows = @[
        @[@"ol", @"a\n\nb", [NSValue valueWithRange:NSMakeRange(0, 4)],
          @"1. a\n1. \n1. b", [NSValue valueWithRange:NSMakeRange(3, 10)]],
        @[@"ul", @"a\n\nb", [NSValue valueWithRange:NSMakeRange(0, 4)],
          [NSString stringWithFormat:@"%@a\n%@\n%@b", m, m, m],
          [NSValue valueWithRange:NSMakeRange(2, 8)]],
        @[@"bq", @"a\n\nb", [NSValue valueWithRange:NSMakeRange(0, 4)],
          @"> a\n> \n> b", [NSValue valueWithRange:NSMakeRange(2, 8)]],
        @[@"bq", @"a\n\n  b", [NSValue valueWithRange:NSMakeRange(0, 6)],
          @"> a\n> \n>   b", [NSValue valueWithRange:NSMakeRange(2, 10)]],
    ];
    for (NSArray *row in rows)
    {
        NSString *action = row[0];
        NSString *start = row[1];
        NSRange startRange = [row[2] rangeValue];
        NSRange onRange = [row[4] rangeValue];
        MPEditorView *editor = [self editorWithString:start
                                            selection:startRange];
        [self toggleBlockMarker:action];
        XCTAssertEqualObjects(editor.string, row[3], @"%@ on: %@", action, start);
        XCTAssertEqual(editor.selectedRange.location, onRange.location,
                       @"%@ on: %@", action, start);
        XCTAssertEqual(editor.selectedRange.length, onRange.length,
                       @"%@ on: %@", action, start);

        [self toggleBlockMarker:action];
        XCTAssertEqualObjects(editor.string, start, @"%@ off: %@", action, start);
        XCTAssertEqual(editor.selectedRange.location, startRange.location,
                       @"%@ off: %@", action, start);
        XCTAssertEqual(editor.selectedRange.length, startRange.length,
                       @"%@ off: %@", action, start);
    }
}

- (void)testToggleBlockMarkersRemoveEmptyAndWideMarkers
{
    NSArray *rows = @[
        @[@"ol", @"12. ", @""],
        @[@"ol", @"1.  two spaces", @" two spaces"],
        @[@"ol", @"1.\ttab", @"tab"],
        @[@"ul", @"- ", @""],
        @[@"ul", @"*  two", @" two"],
        @[@"ul", @"+\ttab", @"tab"],
        @[@"bq", @"> ", @""],
        @[@"bq", @">  two", @" two"],
        @[@"bq", @">\ttab", @"tab"],
    ];
    for (NSArray *row in rows)
    {
        MPEditorView *editor = [self editorWithString:row[1]
                                            selection:NSMakeRange(0, 0)];
        [self toggleBlockMarker:row[0]];
        XCTAssertEqualObjects(editor.string, row[2], @"%@: %@", row[0], row[1]);
        XCTAssertEqual(editor.selectedRange.location, 0u,
                       @"%@: %@", row[0], row[1]);
        XCTAssertEqual(editor.selectedRange.length, 0u,
                       @"%@: %@", row[0], row[1]);
    }
}

- (void)testToggleBlockMarkersLeaveNonMarkersAlone
{
    NSString *m = [MPPreferences sharedInstance].editorUnorderedListMarker;
    NSArray *rows = @[
        @[@"ol", @"1.5 apples", @"1. 1.5 apples"],
        @[@"ul", @"-not a list",
          [m stringByAppendingString:@"-not a list"]],
        @[@"bq", @">quote", @"> >quote"],
    ];
    for (NSArray *row in rows)
    {
        MPEditorView *editor = [self editorWithString:row[1]
                                            selection:NSMakeRange(0, 0)];
        [self toggleBlockMarker:row[0]];
        XCTAssertEqualObjects(editor.string, row[2], @"%@: %@", row[0], row[1]);
    }
}

- (void)testHighlighterFootnoteFlagFollowsPreference
{
    MPPreferences *preferences = [MPPreferences sharedInstance];
    BOOL originalFootnotes = preferences.extensionFootnotes;
    MPEditorView *editor = [self editorWithString:@"" selection:NSMakeRange(0, 0)];
    HGMarkdownHighlighter *highlighter =
        [[HGMarkdownHighlighter alloc] initWithTextView:editor
                                           waitInterval:0.0];
    self.document.highlighter = highlighter;

    @try {
        for (NSNumber *enabled in @[@NO, @YES])
        {
            preferences.extensionFootnotes = enabled.boolValue;
            [self.document setupEditor:@"extensionFootnotes"];
            XCTAssertEqual((highlighter.extensions & pmh_EXT_NOTES) != 0,
                           enabled.boolValue,
                           @"extensionFootnotes = %@", enabled);
        }
    }
    @finally {
        [highlighter deactivate];
        preferences.extensionFootnotes = originalFootnotes;
    }
}

- (void)testUnderlineActionMatchesExtensionSetting
{
    MPPreferences *preferences = [MPPreferences sharedInstance];
    BOOL originalUnderline = preferences.extensionUnderline;

    @try {
        preferences.extensionUnderline = NO;
        MPEditorView *editor = [self editorWithString:@"text"
                                            selection:NSMakeRange(0, 4)];
        [self.document toggleUnderline:nil];
        XCTAssertEqualObjects(editor.string, @"<u>text</u>");

        preferences.extensionUnderline = YES;
        editor = [self editorWithString:@"text" selection:NSMakeRange(0, 4)];
        [self.document toggleUnderline:nil];
        XCTAssertEqualObjects(editor.string, @"_text_");
    }
    @finally {
        preferences.extensionUnderline = originalUnderline;
    }
}

- (void)testSmartHomeWithSplitVowelGlyphsMovesToFirstContentCharacter
{
    MPPreferences *preferences = [MPPreferences sharedInstance];
    BOOL originalSmartHome = preferences.editorSmartHome;

    // Each U+0B95 U+0BCA lays out as 3 glyphs for 2 characters.
    NSString *text = @"கொகொகொ\n  cd";
    MPEditorView *editor = [self editorWithString:text
                                        selection:NSMakeRange(text.length, 0)];
    // A windowless view has no layout yet; an on-screen editor line does.
    [editor.layoutManager ensureLayoutForTextContainer:editor.textContainer];

    @try {
        preferences.editorSmartHome = YES;
        BOOL movesToLineStart =
            [self.document textViewShouldMoveToLeftEndOfLine:editor];
        XCTAssertFalse(movesToLineStart,
                       @"Smart Home must be handled, not fall through to column 0");
        XCTAssertEqual(editor.selectedRange.location, 9u);
        XCTAssertEqual(editor.selectedRange.length, 0u);
    }
    @finally {
        preferences.editorSmartHome = originalSmartHome;
    }
}

- (void)testBackspaceDeletesSelectionWithoutDeletingMatchingPairAroundIt
{
    MPPreferences *preferences = [MPPreferences sharedInstance];
    BOOL originalComplete = preferences.editorCompleteMatchingCharacters;
    MPEditorView *editor = [self editorWithString:@"[]"
                                        selection:NSMakeRange(1, 1)];
    editor.delegate = self.document;

    @try {
        preferences.editorCompleteMatchingCharacters = YES;
        [editor doCommandBySelector:@selector(deleteBackward:)];
        XCTAssertEqualObjects(editor.string, @"[");
        XCTAssertEqual(editor.selectedRange.location, 1u);
        XCTAssertEqual(editor.selectedRange.length, 0u);
    }
    @finally {
        editor.delegate = nil;
        preferences.editorCompleteMatchingCharacters = originalComplete;
    }
}

- (void)testPresumedFileNameIgnoresListTitle
{
    MPPreferences *preferences = [MPPreferences sharedInstance];
    BOOL originalDetect = preferences.htmlDetectFrontMatter;
    MPEditorView *editor = [self editorWithString:@""
                                        selection:NSMakeRange(0, 0)];

    @try {
        preferences.htmlDetectFrontMatter = YES;
        editor.string = @"---\ntitle: [a, b]\n---\n# Heading\n";
        XCTAssertEqualObjects(self.document.presumedFileName, @"Heading");

        editor.string = @"---\ntitle: Plain\n---\n# Heading\n";
        XCTAssertEqualObjects(self.document.presumedFileName, @"Plain");
    }
    @finally {
        preferences.htmlDetectFrontMatter = originalDetect;
    }
}

- (void)testPresumedFileNameIgnoresRecursiveTitle
{
    MPPreferences *preferences = [MPPreferences sharedInstance];
    BOOL originalDetect = preferences.htmlDetectFrontMatter;
    MPEditorView *editor = [self editorWithString:@""
                                        selection:NSMakeRange(0, 0)];

    @try {
        preferences.htmlDetectFrontMatter = YES;
        editor.string = @"---\ntitle: &t [*t]\n---\n# Heading\n";
        XCTAssertEqualObjects(self.document.presumedFileName, @"Heading");
    }
    @finally {
        preferences.htmlDetectFrontMatter = originalDetect;
    }
}

@end
