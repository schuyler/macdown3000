//
//  MPDocumentPathBarTests.m
//  MacDownTests
//
//  The path bar along the bottom of a document window shows the document's
//  file URL, and nothing while the document has no file.
//

#import <XCTest/XCTest.h>
#import "MPDocument.h"
#import "MPDocumentSplitView.h"
#import "MPDocumentWindowTestSupport.h"

@interface MPDocument (PathBarTesting)
@property (weak) MPDocumentSplitView *splitView;
@property (nonatomic, strong) NSSplitView *outerSplitView;
@property (nonatomic, strong) NSView *pathBar;
@property (nonatomic, strong) NSPathControl *pathControl;
@property (readonly) BOOL isSidebarVisible;
- (IBAction)toggleFolderSidebar:(id)sender;
@end

@interface MPDocumentPathBarTests : XCTestCase
@property (strong) NSURL *dir;
@end

@implementation MPDocumentPathBarTests

- (void)setUp
{
    [super setUp];
    NSString *unique = [NSProcessInfo processInfo].globallyUniqueString;
    self.dir = [[NSURL fileURLWithPath:NSTemporaryDirectory()]
                URLByAppendingPathComponent:unique isDirectory:YES];
    [[NSFileManager defaultManager] createDirectoryAtURL:self.dir
        withIntermediateDirectories:YES attributes:nil error:NULL];
    // Resolve /var -> /private/var so URLs compare equal to what NSDocument
    // reports after a save.
    self.dir = self.dir.URLByResolvingSymlinksInPath;
}

- (void)tearDown
{
    [[NSFileManager defaultManager] removeItemAtURL:self.dir error:NULL];
    self.dir = nil;
    [super tearDown];
}

- (NSURL *)writeFileNamed:(NSString *)name
{
    NSURL *url = [self.dir URLByAppendingPathComponent:name];
    [@"# Title\n" writeToURL:url atomically:YES
                    encoding:NSUTF8StringEncoding error:NULL];
    return url;
}

- (void)saveDocument:(MPDocument *)doc toURL:(NSURL *)url
{
    XCTestExpectation *saved = [self expectationWithDescription:@"saved"];
    [doc saveToURL:url ofType:@"net.daringfireball.markdown"
  forSaveOperation:NSSaveAsOperation
 completionHandler:^(NSError *error) {
        XCTAssertNil(error, @"save failed: %@", error);
        [saved fulfill];
    }];
    [self waitForExpectations:@[saved] timeout:10.0];
}

/// Asserts the bar shows `url` and sits below `main`, filling the rest.
- (void)assertDocument:(MPDocument *)doc showsURL:(NSURL *)url
                 below:(NSView *)main
{
    NSWindow *window = doc.windowControllers.firstObject.window;
    [window.contentView layoutSubtreeIfNeeded];

    XCTAssertFalse(doc.pathBar.hidden);
    XCTAssertEqualObjects(doc.pathControl.URL.path, url.path);
    XCTAssertGreaterThan(NSHeight(doc.pathBar.frame), 0.0);
    XCTAssertEqual(NSMinY(doc.pathBar.frame), 0.0);
    XCTAssertEqual(NSMinY(main.frame), NSMaxY(doc.pathBar.frame),
                   @"the main view must end where the bar begins");
    XCTAssertEqual(NSMaxY(main.frame), NSHeight(window.contentView.bounds));
}

- (void)testUntitledDocumentShowsNoPath
{
    MPDocument *doc = [[MPDocument alloc] init];
    NSWindow *window = MPLoadDocumentWindow(doc);
    XCTAssertNotNil(window);

    XCTAssertNotNil(doc.pathBar, @"the bar is installed with the window");
    XCTAssertTrue(doc.pathBar.hidden);
    XCTAssertNil(doc.pathControl.URL);
    XCTAssertEqual(NSHeight(doc.pathBar.frame), 0.0);
    XCTAssertEqual(NSMinY(doc.splitView.frame), 0.0,
                   @"with no file the editor keeps the full window height");
    [doc close];
}

- (void)testOpenedDocumentShowsItsPath
{
    NSURL *url = [self writeFileNamed:@"opened.md"];
    NSError *error = nil;
    MPDocument *doc = [[MPDocument alloc]
        initWithContentsOfURL:url ofType:@"net.daringfireball.markdown"
                        error:&error];
    XCTAssertNotNil(doc, @"%@", error);
    XCTAssertNotNil(MPLoadDocumentWindow(doc));

    [self assertDocument:doc showsURL:url below:doc.splitView];
    [doc close];
}

- (void)testFirstSaveAndSaveAsUpdateThePath
{
    MPDocument *doc = [[MPDocument alloc] init];
    XCTAssertNotNil(MPLoadDocumentWindow(doc));
    XCTAssertTrue(doc.pathBar.hidden);

    NSURL *first = [self.dir URLByAppendingPathComponent:@"first.md"];
    [self saveDocument:doc toURL:first];
    [self assertDocument:doc showsURL:first below:doc.splitView];

    NSURL *second = [self.dir URLByAppendingPathComponent:@"second.md"];
    [self saveDocument:doc toURL:second];
    [self assertDocument:doc showsURL:second below:doc.splitView];
    [doc close];
}

- (void)testWorkspaceDocumentPlacesBarBelowSidebarSplitView
{
    NSURL *url = [self writeFileNamed:@"in-workspace.md"];
    NSError *error = nil;
    MPDocument *doc = [[MPDocument alloc]
        initWithContentsOfURL:url ofType:@"net.daringfireball.markdown"
                        error:&error];
    XCTAssertNotNil(doc, @"%@", error);
    doc.workspaceRootURL = self.dir;
    XCTAssertNotNil(MPLoadDocumentWindow(doc));

    XCTAssertNotNil(doc.outerSplitView);
    [self assertDocument:doc showsURL:url below:doc.outerSplitView];

    // Hiding and showing the sidebar rearranges the outer split view's panes
    // only; the bar stays below it.
    [doc toggleFolderSidebar:nil];
    XCTAssertFalse(doc.isSidebarVisible);
    [self assertDocument:doc showsURL:url below:doc.outerSplitView];
    [doc toggleFolderSidebar:nil];
    XCTAssertTrue(doc.isSidebarVisible);
    [self assertDocument:doc showsURL:url below:doc.outerSplitView];
    [doc close];
}

@end
