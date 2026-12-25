//
//  MPRendererEdgeCaseTests.m
//  MacDownTests
//
//  Additional renderer scenarios for edge cases including nil data source,
//  empty markdown, extension combinations, malformed HTML in code blocks,
//  and concurrent render requests.
//
//  Created for Issue #234: Test Coverage Phase 1b
//

#import <XCTest/XCTest.h>
#import "MPRenderer.h"
#import "MPRendererTestHelpers.h"
#import "hoedown/document.h"
#import "hoedown_html_patch.h"


// Substring proving Prism was NOT embedded. Confirmed absent from the
// bundled diagram assets (mermaid.min.js, mermaid.init.js, viz.js,
// viz.init.js), so a false absence-check pass can't come from a diagram
// script instead of real Prism content. Only ever asserted as ABSENT: the
// Prism submodule may not be checked out in this environment, so its real
// content cannot be reliably asserted present here (GitHub issue #541).
static NSString * const kMPTestPrismAbsenceMarker = @"Prism.highlightAll";


#pragma mark - Test Class

@interface MPRendererEdgeCaseTests : XCTestCase
@property (nonatomic, strong) MPRenderer *renderer;
@property (nonatomic, strong) MPMockRendererDataSource *dataSource;
@property (nonatomic, strong) MPMockRendererDelegate *delegate;
@end


@implementation MPRendererEdgeCaseTests

- (void)setUp
{
    [super setUp];

    self.dataSource = [[MPMockRendererDataSource alloc] init];
    self.delegate = [[MPMockRendererDelegate alloc] init];

    self.renderer = [[MPRenderer alloc] init];
    self.renderer.dataSource = self.dataSource;
    self.renderer.delegate = self.delegate;
}

- (void)tearDown
{
    self.renderer = nil;
    self.dataSource = nil;
    self.delegate = nil;
    [super tearDown];
}


#pragma mark - Helpers

// Counts non-overlapping occurrences of `substring` within `string`. Used
// to guard against double-inclusion regressions (e.g. a diagram init
// script being embedded twice).
- (NSUInteger)mp_occurrencesOfSubstring:(NSString *)substring
                               inString:(NSString *)string
{
    if (string.length == 0 || substring.length == 0)
        return 0;
    return [string componentsSeparatedByString:substring].count - 1;
}


#pragma mark - Nil Data Source Tests

- (void)testRendererWithNilDataSource
{
    self.renderer.dataSource = nil;

    // Should handle gracefully without crashing
    XCTAssertNoThrow([self.renderer parseMarkdown:nil],
                     @"Should handle nil dataSource gracefully");
}

- (void)testRendererHTMLExportWithNilDataSource
{
    self.renderer.dataSource = nil;

    // Export should not crash, may return nil or empty
    XCTAssertNoThrow({
        NSString *html = [self.renderer HTMLForExportWithStyles:NO highlighting:NO];
        // Result may be nil or empty, which is acceptable
        (void)html;
    }, @"HTML export should not crash with nil dataSource");
}

- (void)testRendererWithNilDelegate
{
    self.renderer.delegate = nil;
    self.dataSource.markdown = @"# Test";

    // Should handle gracefully
    XCTAssertNoThrow([self.renderer parseMarkdown:self.dataSource.markdown],
                     @"Should handle nil delegate gracefully");
}

- (void)testRendererWithBothNilDataSourceAndDelegate
{
    self.renderer.dataSource = nil;
    self.renderer.delegate = nil;

    XCTAssertNoThrow([self.renderer parseMarkdown:@"# Test"],
                     @"Should handle both nil gracefully");
}


#pragma mark - Empty Markdown Tests

- (void)testRendererWithEmptyMarkdown
{
    self.dataSource.markdown = @"";

    [self.renderer parseMarkdown:self.dataSource.markdown];
    NSString *html = [self.renderer HTMLForExportWithStyles:NO highlighting:NO];

    XCTAssertNotNil(html, @"Should produce HTML for empty input");
}

- (void)testRendererWithNilMarkdown
{
    self.dataSource.markdown = nil;

    XCTAssertNoThrow([self.renderer parseMarkdown:self.dataSource.markdown],
                     @"Should handle nil markdown");

    NSString *html = [self.renderer HTMLForExportWithStyles:NO highlighting:NO];
    // Result may vary, just verify no crash
    (void)html;
}

- (void)testRendererWithWhitespaceOnlyMarkdown
{
    self.dataSource.markdown = @"   \n\n\t\t\n   ";

    [self.renderer parseMarkdown:self.dataSource.markdown];
    NSString *html = [self.renderer HTMLForExportWithStyles:NO highlighting:NO];

    XCTAssertNotNil(html, @"Should handle whitespace-only input");
}

- (void)testRendererWithSingleNewline
{
    self.dataSource.markdown = @"\n";

    [self.renderer parseMarkdown:self.dataSource.markdown];
    NSString *html = [self.renderer HTMLForExportWithStyles:NO highlighting:NO];

    XCTAssertNotNil(html, @"Should handle single newline");
}

- (void)testRendererFormatsGitHubAlertBlockquote
{
    self.dataSource.markdown = @"> [!WARNING]\n> Check this before release.";

    [self.renderer parseMarkdown:self.dataSource.markdown];
    NSString *html = self.renderer.currentHtml;

    XCTAssertTrue([html containsString:@"markdown-alert markdown-alert-warning"],
                  @"Should render warning alert container");
    XCTAssertTrue([html containsString:@"markdown-alert-title\">Warning"],
                  @"Should render alert title");
    XCTAssertTrue([html containsString:@"<p>Check this before release.</p>"],
                  @"Should preserve alert body");
    XCTAssertFalse([html containsString:@"[!WARNING]"],
                   @"Should remove GitHub alert marker");
}

- (void)testRendererLeavesNormalBlockquoteAlone
{
    self.dataSource.markdown = @"> Ordinary quote";

    [self.renderer parseMarkdown:self.dataSource.markdown];
    NSString *html = self.renderer.currentHtml;

    XCTAssertTrue([html containsString:@"<blockquote>"],
                  @"Should keep ordinary blockquotes");
    XCTAssertFalse([html containsString:@"markdown-alert"],
                   @"Should not convert ordinary blockquotes to alerts");
}


#pragma mark - Preview Security Tests

- (void)testPreviewRenderIncludesContentSecurityPolicyAndCheckboxToken
{
    self.renderer.rendererFlags = HOEDOWN_HTML_USE_TASK_LIST;
    self.dataSource.markdown = @"- [ ] Task";

    [self.renderer parseMarkdown:self.dataSource.markdown];
    [self.renderer render];

    NSString *html = self.delegate.lastHTML;
    XCTAssertNotNil(html, @"Preview render should produce HTML");
    XCTAssertTrue([html containsString:@"Content-Security-Policy"],
                  @"Preview HTML should include a CSP meta tag");
    XCTAssertTrue([html containsString:@"script-src &#39;self&#39; file: https://cdnjs.cloudflare.com &#39;unsafe-eval&#39;"],
                  @"CSP should whitelist only bundled scripts and the MathJax CDN");
    XCTAssertTrue([html containsString:@"name=\"macdown-checkbox-token\""],
                  @"Preview HTML should include a checkbox bridge token");
    XCTAssertTrue([html containsString:@"table-resize.js"],
                  @"Preview HTML should include live table resizing behavior");
    XCTAssertFalse([html containsString:@"name=\"macdown-table-layout-token\""],
                   @"Ephemeral table resizing uses no native bridge token");
    XCTAssertFalse([html containsString:@"id=\"macdown-table-layouts\""],
                   @"Ephemeral table resizing uses no injected layout data");
    XCTAssertTrue(self.renderer.checkboxBridgeToken.length > 0,
                  @"Renderer should expose the active checkbox bridge token");
}

- (void)testPreviewRenderKeepsCheckboxBridgeTokenStableAcrossRenders
{
    self.renderer.rendererFlags = HOEDOWN_HTML_USE_TASK_LIST;
    self.dataSource.markdown = @"- [ ] Task";

    [self.renderer parseMarkdown:self.dataSource.markdown];
    [self.renderer render];
    NSString *firstToken = [self.renderer.checkboxBridgeToken copy];

    [self.renderer render];
    NSString *secondToken = [self.renderer.checkboxBridgeToken copy];

    XCTAssertEqualObjects(firstToken, secondToken,
                          @"DOM-only preview refreshes keep the original head meta tags, so the checkbox bridge token must remain stable across renders");
    XCTAssertTrue([self.delegate.lastHTML containsString:firstToken],
                  @"Rendered preview HTML should continue to expose the active checkbox bridge token");
}

- (void)testHTMLExportDoesNotIncludePreviewOnlySecurityMetaTags
{
    self.renderer.rendererFlags = HOEDOWN_HTML_USE_TASK_LIST;
    self.dataSource.markdown = @"- [ ] Task";

    [self.renderer parseMarkdown:self.dataSource.markdown];
    NSString *html = [self.renderer HTMLForExportWithStyles:NO highlighting:NO];

    XCTAssertNotNil(html, @"Export should produce HTML");
    XCTAssertFalse([html containsString:@"Content-Security-Policy"],
                   @"Preview-only CSP should not be embedded into exports");
    XCTAssertFalse([html containsString:@"macdown-checkbox-token"],
                   @"Preview-only checkbox tokens should not leak into exports");
    XCTAssertFalse([html containsString:@"table-resize.js"],
                   @"Preview-only table resizing script should not leak into exports");
}


#pragma mark - Checkbox Probe Tests

- (void)testCheckboxProbeReportsStatesAndLeavesThemOutOfTheHTML
{
    self.renderer.rendererFlags = HOEDOWN_HTML_USE_TASK_LIST;

    NSString *states = nil;
    NSString *html = [self.renderer
        checkboxProbeHTMLForMarkdown:@"- [ ] a\n    - [x] b\n- [-] c\n"
                              states:&states];

    XCTAssertEqualObjects(states, @"x -",
                          @"States come in data-checkbox-index order: the "
                          @"nested item first");
    for (NSString *index in @[@"0", @"1", @"2"])
    {
        NSString *input = [NSString stringWithFormat:
            @"<input type=\"checkbox\" data-checkbox-index=\"%@\">", index];
        XCTAssertTrue([html containsString:input],
                      @"Checkbox %@ should be written without a state: %@",
                      index, html);
    }

    NSString *otherStates = nil;
    NSString *otherHTML = [self.renderer
        checkboxProbeHTMLForMarkdown:@"- [x] a\n    - [ ] b\n- [X] c\n"
                              states:&otherStates];
    XCTAssertEqualObjects(otherStates, @" xx");
    XCTAssertEqualObjects(otherHTML, html,
                          @"Texts that differ only in checkbox states should "
                          @"give equal probe HTML");
}

- (void)testCheckboxProbeFindsCheckboxesWithTaskListsOff
{
    self.renderer.rendererFlags = 0;

    NSString *states = nil;
    [self.renderer checkboxProbeHTMLForMarkdown:@"- [x] a\n- [ ] b\n"
                                         states:&states];

    XCTAssertEqualObjects(states, @"x ");
}

- (void)testCheckboxProbeLeavesTheRendererStateAlone
{
    self.delegate.extensions = HOEDOWN_EXT_FENCED_CODE;
    self.renderer.rendererFlags = HOEDOWN_HTML_USE_TASK_LIST;
    self.dataSource.markdown = @"- [x] parsed\n";
    [self.renderer parseMarkdown:self.dataSource.markdown];
    NSString *parsedHTML = [self.renderer.currentHtml copy];
    XCTAssertTrue([parsedHTML containsString:
                      @"<input type=\"checkbox\" checked "],
                  @"A parse writes checkbox states: %@", parsedHTML);
    XCTAssertEqualObjects([self.renderer valueForKey:@"currentLanguages"],
                          @[], @"Precondition: the parse met no code block");

    NSString *states = nil;
    [self.renderer
        checkboxProbeHTMLForMarkdown:@"```ruby\nputs 1\n```\n\n- [ ] probed\n"
                              states:&states];

    XCTAssertEqualObjects(states, @" ");
    XCTAssertEqualObjects(self.renderer.currentHtml, parsedHTML,
                          @"A probe should not replace the parsed HTML");
    XCTAssertEqualObjects([self.renderer valueForKey:@"currentLanguages"],
                          @[], @"A probe should not record languages");
}


#pragma mark - Extension Combination Tests

- (void)testRendererExtensionTablesOnly
{
    self.delegate.extensions = HOEDOWN_EXT_TABLES;
    self.dataSource.markdown = @"| A | B |\n|---|---|\n| 1 | 2 |";

    [self.renderer parseMarkdown:self.dataSource.markdown];
    NSString *html = [self.renderer HTMLForExportWithStyles:NO highlighting:NO];

    XCTAssertTrue([html containsString:@"<table"], @"Should render table");
}

- (void)testRendererExtensionFencedCodeOnly
{
    self.delegate.extensions = HOEDOWN_EXT_FENCED_CODE;
    self.dataSource.markdown = @"```\ncode here\n```";

    [self.renderer parseMarkdown:self.dataSource.markdown];
    NSString *html = [self.renderer HTMLForExportWithStyles:NO highlighting:NO];

    XCTAssertTrue([html containsString:@"<code"] || [html containsString:@"<pre"],
                  @"Should render code block");
}

- (void)testRendererExtensionStrikethroughOnly
{
    self.delegate.extensions = HOEDOWN_EXT_STRIKETHROUGH;
    self.dataSource.markdown = @"~~deleted~~";

    [self.renderer parseMarkdown:self.dataSource.markdown];
    NSString *html = [self.renderer HTMLForExportWithStyles:NO highlighting:NO];

    XCTAssertTrue([html containsString:@"<del>"] || [html containsString:@"<s>"],
                  @"Should render strikethrough");
}

- (void)testRendererExtensionFootnotesOnly
{
    self.delegate.extensions = HOEDOWN_EXT_FOOTNOTES;
    self.dataSource.markdown = @"Text with footnote[^1].\n\n[^1]: Footnote content.";

    [self.renderer parseMarkdown:self.dataSource.markdown];
    NSString *html = [self.renderer HTMLForExportWithStyles:NO highlighting:NO];

    XCTAssertNotNil(html, @"Should handle footnotes");
}

- (void)testRendererExtensionTablesAndFencedCode
{
    self.delegate.extensions = HOEDOWN_EXT_TABLES | HOEDOWN_EXT_FENCED_CODE;
    self.dataSource.markdown = @"| Header |\n|---|\n| Cell |\n\n```js\ncode\n```";

    [self.renderer parseMarkdown:self.dataSource.markdown];
    NSString *html = [self.renderer HTMLForExportWithStyles:NO highlighting:NO];

    XCTAssertTrue([html containsString:@"<table"], @"Should render table");
    XCTAssertTrue([html containsString:@"<code"] || [html containsString:@"<pre"],
                  @"Should render code");
}

- (void)testRendererExtensionTablesAndStrikethrough
{
    self.delegate.extensions = HOEDOWN_EXT_TABLES | HOEDOWN_EXT_STRIKETHROUGH;
    self.dataSource.markdown = @"| ~~A~~ | B |\n|---|---|\n| 1 | 2 |";

    [self.renderer parseMarkdown:self.dataSource.markdown];
    NSString *html = [self.renderer HTMLForExportWithStyles:NO highlighting:NO];

    XCTAssertTrue([html containsString:@"<table"], @"Should render table");
    XCTAssertTrue([html containsString:@"<del>"] || [html containsString:@"<s>"],
                  @"Should render strikethrough in table");
}

- (void)testRendererExtensionAllCombined
{
    self.delegate.extensions = HOEDOWN_EXT_TABLES |
                               HOEDOWN_EXT_FENCED_CODE |
                               HOEDOWN_EXT_STRIKETHROUGH |
                               HOEDOWN_EXT_FOOTNOTES |
                               HOEDOWN_EXT_AUTOLINK;

    self.dataSource.markdown = @"# Heading\n\n"
                               @"| A | B |\n|---|---|\n| 1 | 2 |\n\n"
                               @"~~deleted~~ and https://example.com\n\n"
                               @"```javascript\nconst x = 1;\n```\n\n"
                               @"Footnote[^1]\n\n[^1]: Note content.";

    [self.renderer parseMarkdown:self.dataSource.markdown];
    NSString *html = [self.renderer HTMLForExportWithStyles:NO highlighting:NO];

    XCTAssertNotNil(html, @"Should handle all extensions combined");
    XCTAssertTrue([html containsString:@"<table"], @"Should render table");
}

- (void)testRendererNoExtensions
{
    self.delegate.extensions = 0;
    self.dataSource.markdown = @"| A | B |\n|---|---|\n| 1 | 2 |";

    [self.renderer parseMarkdown:self.dataSource.markdown];
    NSString *html = [self.renderer HTMLForExportWithStyles:NO highlighting:NO];

    XCTAssertFalse([html containsString:@"<table"],
                   @"Should not render table without extension");
}


#pragma mark - Empty Table Header Tests

- (void)testRendererOmitsTheadWhenHeaderCellsAreBlank
{
    self.delegate.extensions = HOEDOWN_EXT_TABLES;
    self.dataSource.markdown = @"| | |\n|---|---|\n| 1 | 2 |";

    [self.renderer parseMarkdown:self.dataSource.markdown];
    NSString *html = [self.renderer HTMLForExportWithStyles:NO highlighting:NO];

    XCTAssertFalse([html containsString:@"<thead>"],
                   @"A header row with only blank cells should not render a <thead>");
}

- (void)testRendererKeepsTheadWhenHeaderCellContainsImage
{
    self.delegate.extensions = HOEDOWN_EXT_TABLES;
    self.dataSource.markdown = @"| ![alt](img.png) | |\n|---|---|\n| 1 | 2 |";

    [self.renderer parseMarkdown:self.dataSource.markdown];
    NSString *html = [self.renderer HTMLForExportWithStyles:NO highlighting:NO];

    XCTAssertTrue([html containsString:@"<thead>"],
                  @"A header cell containing only an image is not blank");
}

- (void)testRendererKeepsTheadWhenHeaderCellContainsVisibleEntity
{
    self.delegate.extensions = HOEDOWN_EXT_TABLES;
    self.dataSource.markdown = @"| &copy; | |\n|---|---|\n| 1 | 2 |";

    [self.renderer parseMarkdown:self.dataSource.markdown];
    NSString *html = [self.renderer HTMLForExportWithStyles:NO highlighting:NO];

    XCTAssertTrue([html containsString:@"<thead>"],
                  @"A header cell containing a visible entity like &copy; is not blank");
}

- (void)testRendererOmitsTheadWhenHeaderCellContainsOnlyNbsp
{
    self.delegate.extensions = HOEDOWN_EXT_TABLES;
    self.dataSource.markdown = @"| &nbsp; | |\n|---|---|\n| 1 | 2 |";

    [self.renderer parseMarkdown:self.dataSource.markdown];
    NSString *html = [self.renderer HTMLForExportWithStyles:NO highlighting:NO];

    XCTAssertFalse([html containsString:@"<thead>"],
                   @"A header row with only whitespace entities like &nbsp; is still blank");
}

- (void)testRendererOmitsTheadWhenHeaderCellContainsOnlyNumericNbsp
{
    self.delegate.extensions = HOEDOWN_EXT_TABLES;
    self.dataSource.markdown = @"| &#160; | |\n|---|---|\n| 1 | 2 |";

    [self.renderer parseMarkdown:self.dataSource.markdown];
    NSString *html = [self.renderer HTMLForExportWithStyles:NO highlighting:NO];

    XCTAssertFalse([html containsString:@"<thead>"],
                   @"A header row with only a numeric NBSP reference is still blank");
}

- (void)testRendererKeepsTheadWhenHeaderCellContainsUppercaseImageTag
{
    self.delegate.extensions = HOEDOWN_EXT_TABLES;
    self.dataSource.markdown = @"| <IMG SRC=\"img.png\"> | |\n|---|---|\n| 1 | 2 |";

    [self.renderer parseMarkdown:self.dataSource.markdown];
    NSString *html = [self.renderer HTMLForExportWithStyles:NO highlighting:NO];

    XCTAssertTrue([html containsString:@"<thead>"],
                  @"Tag-name matching for replaced elements should be case-insensitive");
}

- (void)testRendererKeepsTheadWhenOneOfSeveralHeaderCellsHasContent
{
    self.delegate.extensions = HOEDOWN_EXT_TABLES;
    self.dataSource.markdown = @"| | Header | |\n|---|---|---|\n| 1 | 2 | 3 |";

    [self.renderer parseMarkdown:self.dataSource.markdown];
    NSString *html = [self.renderer HTMLForExportWithStyles:NO highlighting:NO];

    XCTAssertTrue([html containsString:@"<thead>"],
                  @"A header row is not blank if any single cell has visible content");
}


#pragma mark - Malformed HTML in Code Blocks Tests

- (void)testRendererWithScriptTagInCodeBlock
{
    self.delegate.extensions = HOEDOWN_EXT_FENCED_CODE;
    self.dataSource.markdown = @"```html\n<script>alert('xss')</script>\n```";

    [self.renderer parseMarkdown:self.dataSource.markdown];
    NSString *html = [self.renderer HTMLForExportWithStyles:NO highlighting:NO];

    XCTAssertNotNil(html, @"Should produce HTML");
    // Script tag should be escaped in code block
    XCTAssertTrue([html containsString:@"&lt;script"] ||
                  [html containsString:@"<code"] ||
                  ![html containsString:@"<script>alert"],
                  @"Should escape or contain script tag safely");
}

- (void)testRendererWithStyleTagInCodeBlock
{
    self.delegate.extensions = HOEDOWN_EXT_FENCED_CODE;
    self.dataSource.markdown = @"```css\n</style><script>bad()</script>\n```";

    [self.renderer parseMarkdown:self.dataSource.markdown];
    NSString *html = [self.renderer HTMLForExportWithStyles:NO highlighting:NO];

    XCTAssertNotNil(html, @"Should handle style tag attempts");
}

- (void)testRendererWithBrokenHTMLInCodeBlock
{
    self.delegate.extensions = HOEDOWN_EXT_FENCED_CODE;
    self.dataSource.markdown = @"```html\n<div><span>unclosed\n</div>\n```";

    [self.renderer parseMarkdown:self.dataSource.markdown];
    NSString *html = [self.renderer HTMLForExportWithStyles:NO highlighting:NO];

    XCTAssertNotNil(html, @"Should handle broken HTML in code block");
}

- (void)testRendererWithHTMLEntitiesInCodeBlock
{
    self.delegate.extensions = HOEDOWN_EXT_FENCED_CODE;
    self.dataSource.markdown = @"```\n&lt; &gt; &amp; &quot;\n```";

    [self.renderer parseMarkdown:self.dataSource.markdown];
    NSString *html = [self.renderer HTMLForExportWithStyles:NO highlighting:NO];

    XCTAssertNotNil(html, @"Should handle HTML entities in code");
}

- (void)testRendererWithDeepNestedTagsInCodeBlock
{
    self.delegate.extensions = HOEDOWN_EXT_FENCED_CODE;
    NSMutableString *nested = [NSMutableString string];
    for (int i = 0; i < 100; i++) {
        [nested appendString:@"<div>"];
    }
    for (int i = 0; i < 100; i++) {
        [nested appendString:@"</div>"];
    }
    self.dataSource.markdown = [NSString stringWithFormat:@"```\n%@\n```", nested];

    [self.renderer parseMarkdown:self.dataSource.markdown];
    NSString *html = [self.renderer HTMLForExportWithStyles:NO highlighting:NO];

    XCTAssertNotNil(html, @"Should handle deeply nested tags");
}


#pragma mark - Multiple Parse Tests

- (void)testRapidConsecutiveParses
{
    // Perform many rapid parses
    for (int i = 0; i < 100; i++) {
        self.dataSource.markdown = [NSString stringWithFormat:@"# Parse %d\n\nContent %d", i, i];
        [self.renderer parseMarkdown:self.dataSource.markdown];
    }

    // Final parse should work correctly
    NSString *html = [self.renderer HTMLForExportWithStyles:NO highlighting:NO];
    XCTAssertTrue([html containsString:@"99"], @"Should have last content");
}

- (void)testParseWithVaryingContentSizes
{
    // Start with small content
    self.dataSource.markdown = @"# Small";
    [self.renderer parseMarkdown:self.dataSource.markdown];

    // Then very large content
    NSMutableString *large = [NSMutableString string];
    for (int i = 0; i < 1000; i++) {
        [large appendFormat:@"## Heading %d\n\nParagraph %d\n\n", i, i];
    }
    self.dataSource.markdown = large;
    [self.renderer parseMarkdown:self.dataSource.markdown];

    // Then small again
    self.dataSource.markdown = @"# Small Again";
    [self.renderer parseMarkdown:self.dataSource.markdown];

    NSString *html = [self.renderer HTMLForExportWithStyles:NO highlighting:NO];
    XCTAssertTrue([html containsString:@"Small Again"], @"Should have final content");
}


#pragma mark - Concurrent Render Requests Tests

- (void)testConcurrentRenderRequests
{
    XCTestExpectation *expectation = [self expectationWithDescription:@"Concurrent renders"];
    expectation.expectedFulfillmentCount = 10;

    dispatch_queue_t queue = dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0);

    for (int i = 0; i < 10; i++) {
        dispatch_async(queue, ^{
            @autoreleasepool {
                // Each concurrent request creates its own renderer
                MPRenderer *localRenderer = [[MPRenderer alloc] init];
                MPMockRendererDataSource *localDataSource = [[MPMockRendererDataSource alloc] init];
                MPMockRendererDelegate *localDelegate = [[MPMockRendererDelegate alloc] init];

                localRenderer.dataSource = localDataSource;
                localRenderer.delegate = localDelegate;

                localDataSource.markdown = [NSString stringWithFormat:@"# Thread %d", i];
                [localRenderer parseMarkdown:localDataSource.markdown];

                NSString *html = [localRenderer HTMLForExportWithStyles:NO highlighting:NO];
                XCTAssertNotNil(html, @"Should produce HTML in concurrent context");

                [expectation fulfill];
            }
        });
    }

    [self waitForExpectationsWithTimeout:10.0 handler:nil];
}

- (void)testSameRendererFromMultipleThreads
{
    // This tests thread safety of a single renderer instance
    // Note: MPRenderer may or may not be thread-safe, this tests behavior

    XCTestExpectation *expectation = [self expectationWithDescription:@"Same renderer threads"];
    __block NSInteger completedCount = 0;
    __block NSLock *lock = [[NSLock alloc] init];

    dispatch_queue_t queue = dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0);

    for (int i = 0; i < 5; i++) {
        dispatch_async(queue, ^{
            @autoreleasepool {
                // All threads use the same renderer - testing thread safety
                self.dataSource.markdown = [NSString stringWithFormat:@"# Concurrent %d", i];

                @try {
                    [self.renderer parseMarkdown:self.dataSource.markdown];
                }
                @catch (NSException *exception) {
                    // Expected if not thread-safe
                }

                [lock lock];
                completedCount++;
                if (completedCount == 5) {
                    [expectation fulfill];
                }
                [lock unlock];
            }
        });
    }

    [self waitForExpectationsWithTimeout:10.0 handler:nil];

    // Verify renderer is still usable after concurrent access
    self.dataSource.markdown = @"# After Concurrent";
    XCTAssertNoThrow([self.renderer parseMarkdown:self.dataSource.markdown],
                     @"Renderer should be usable after concurrent access");
}

/**
 * Each document parses on its own queue, so two documents can render at the
 * same moment. Every render must number its own checkboxes from 0 in order:
 * the preview sends that number back when a checkbox is clicked.
 */
- (void)testConcurrentRendersNumberCheckboxesIndependently
{
    const NSUInteger checkboxCount = 300;
    NSMutableString *markdown = [NSMutableString string];
    for (NSUInteger i = 0; i < checkboxCount; i++)
        [markdown appendFormat:@"- [ ] Task %lu\n", i];

    NSRegularExpression *regex = [NSRegularExpression
        regularExpressionWithPattern:@"data-checkbox-index=\"(\\d+)\""
                             options:0 error:NULL];

    const size_t renderCount = 40;
    __block NSUInteger misnumberedRenders = 0;
    NSLock *lock = [[NSLock alloc] init];
    dispatch_queue_t queue =
        dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0);
    dispatch_apply(renderCount, queue, ^(size_t iteration) {
        @autoreleasepool
        {
            MPRenderer *renderer = [[MPRenderer alloc] init];
            MPMockRendererDataSource *dataSource =
                [[MPMockRendererDataSource alloc] init];
            MPMockRendererDelegate *delegate =
                [[MPMockRendererDelegate alloc] init];
            renderer.dataSource = dataSource;
            renderer.delegate = delegate;
            renderer.rendererFlags = HOEDOWN_HTML_USE_TASK_LIST;
            dataSource.markdown = markdown;
            [renderer parseMarkdown:markdown];

            NSString *html = renderer.currentHtml;
            NSArray<NSTextCheckingResult *> *matches =
                [regex matchesInString:html options:0
                                 range:NSMakeRange(0, html.length)];
            BOOL numbered = matches.count == checkboxCount;
            for (NSUInteger i = 0; numbered && i < matches.count; i++)
            {
                NSRange range = [matches[i] rangeAtIndex:1];
                NSString *index = [html substringWithRange:range];
                numbered = index.integerValue == (NSInteger)i;
            }

            [lock lock];
            if (!numbered)
                misnumberedRenders++;
            [lock unlock];
        }
    });

    XCTAssertEqual(misnumberedRenders, 0,
                   @"%lu of %zu concurrent renders did not number their "
                   @"checkboxes 0..%lu in order",
                   misnumberedRenders, renderCount, checkboxCount - 1);
}


#pragma mark - Special Content Tests

- (void)testRendererWithNullCharacter
{
    // Markdown with embedded null character
    char bytes[] = {'#', ' ', 'T', 'e', 's', 't', '\0', ' ', 'E', 'n', 'd'};
    NSString *markdown = [[NSString alloc] initWithBytes:bytes
                                                  length:sizeof(bytes)
                                                encoding:NSUTF8StringEncoding];

    if (markdown) {
        self.dataSource.markdown = markdown;
        XCTAssertNoThrow([self.renderer parseMarkdown:self.dataSource.markdown],
                         @"Should handle null character");
    }
}

- (void)testRendererWithVeryLongLine
{
    // Single very long line
    NSMutableString *longLine = [NSMutableString string];
    for (int i = 0; i < 10000; i++) {
        [longLine appendString:@"word "];
    }
    self.dataSource.markdown = longLine;

    [self.renderer parseMarkdown:self.dataSource.markdown];
    NSString *html = [self.renderer HTMLForExportWithStyles:NO highlighting:NO];

    XCTAssertNotNil(html, @"Should handle very long line");
}

- (void)testRendererWithManyHeadings
{
    // Document with many headings of varying levels
    NSMutableString *markdown = [NSMutableString string];
    for (int i = 0; i < 500; i++) {
        int level = (i % 6) + 1;
        NSString *hashes = [@"" stringByPaddingToLength:level
                                              withString:@"#"
                                         startingAtIndex:0];
        [markdown appendFormat:@"%@ Heading %d\n\n", hashes, i];
    }
    self.dataSource.markdown = markdown;

    [self.renderer parseMarkdown:self.dataSource.markdown];
    NSString *html = [self.renderer HTMLForExportWithStyles:NO highlighting:NO];

    XCTAssertNotNil(html, @"Should handle many headings");
    XCTAssertTrue([html containsString:@"<h1 "], @"Should have h1");
    XCTAssertTrue([html containsString:@"<h6 "], @"Should have h6");
}

- (void)testRendererWithDeeplyNestedLists
{
    // Deeply nested list
    NSMutableString *markdown = [NSMutableString string];
    for (int i = 0; i < 20; i++) {
        NSString *indent = [@"" stringByPaddingToLength:i * 4
                                              withString:@" "
                                         startingAtIndex:0];
        [markdown appendFormat:@"%@- Level %d\n", indent, i];
    }
    self.dataSource.markdown = markdown;

    [self.renderer parseMarkdown:self.dataSource.markdown];
    NSString *html = [self.renderer HTMLForExportWithStyles:NO highlighting:NO];

    XCTAssertNotNil(html, @"Should handle deeply nested lists");
}


#pragma mark - MathJax and Special Rendering Tests

- (void)testRendererWithMathJaxEnabled
{
    self.delegate.mathJax = YES;
    self.dataSource.markdown = @"Inline $x^2$ and display:\n\n$$\\sum_{i=1}^n x_i$$";

    [self.renderer parseMarkdown:self.dataSource.markdown];
    NSString *html =
        [self.renderer HTMLForExportWithStyles:YES highlighting:NO];

    XCTAssertNotNil(html, @"Should handle MathJax content");
}

- (void)testRendererWithMermaidEnabled
{
    self.delegate.mermaid = YES;
    self.delegate.extensions = HOEDOWN_EXT_FENCED_CODE;
    self.dataSource.markdown = @"```mermaid\ngraph TD;\n    A-->B;\n```";

    [self.renderer parseMarkdown:self.dataSource.markdown];
    NSString *html =
        [self.renderer HTMLForExportWithStyles:YES highlighting:NO];

    XCTAssertNotNil(html, @"Should handle Mermaid diagrams");
    XCTAssertTrue([html containsString:@"mermaid.initialize("],
                  @"Mermaid init script should be embedded in exports even "
                  @"when highlighting is off (issue #541)");
    XCTAssertFalse([html containsString:kMPTestPrismAbsenceMarker],
                   @"Prism should not be embedded when highlighting is off");
    XCTAssertFalse([html containsString:@"function doGraphviz(engine) {"],
                   @"Graphviz script should not be embedded when only "
                   @"Mermaid is enabled");
}

- (void)testRendererWithGraphvizEnabled
{
    self.delegate.graphviz = YES;
    self.delegate.extensions = HOEDOWN_EXT_FENCED_CODE;
    self.dataSource.markdown = @"```dot\ndigraph G { A -> B }\n```";

    [self.renderer parseMarkdown:self.dataSource.markdown];
    NSString *html =
        [self.renderer HTMLForExportWithStyles:YES highlighting:NO];

    XCTAssertNotNil(html, @"Should handle Graphviz diagrams");
    XCTAssertTrue([html containsString:@"function doGraphviz(engine) {"],
                  @"Graphviz init script should be embedded in exports even "
                  @"when highlighting is off (issue #541)");
    XCTAssertFalse([html containsString:kMPTestPrismAbsenceMarker],
                   @"Prism should not be embedded when highlighting is off");
    XCTAssertFalse([html containsString:@"mermaid.initialize("],
                   @"Mermaid script should not be embedded when only "
                   @"Graphviz is enabled");
}

- (void)testRendererExportDiagramsWithHighlightingOffBothPresent
{
    self.delegate.mermaid = YES;
    self.delegate.graphviz = YES;
    self.delegate.extensions = HOEDOWN_EXT_FENCED_CODE;
    self.dataSource.markdown = @"```mermaid\ngraph TD;\n    A-->B;\n```\n\n"
                               @"```dot\ndigraph G { A -> B }\n```";

    [self.renderer parseMarkdown:self.dataSource.markdown];
    NSString *html =
        [self.renderer HTMLForExportWithStyles:YES highlighting:NO];

    XCTAssertTrue([html containsString:@"mermaid.initialize("],
                  @"Mermaid init script should be embedded when both "
                  @"diagram types are enabled and highlighting is off");
    XCTAssertTrue([html containsString:@"function doGraphviz(engine) {"],
                  @"Graphviz init script should be embedded when both "
                  @"diagram types are enabled and highlighting is off");
}

- (void)testRendererExportMermaidWithHighlightingOnIncludedOnce
{
    self.delegate.mermaid = YES;
    self.delegate.extensions = HOEDOWN_EXT_FENCED_CODE;
    self.dataSource.markdown = @"```mermaid\ngraph TD;\n    A-->B;\n```";

    [self.renderer parseMarkdown:self.dataSource.markdown];
    NSString *html =
        [self.renderer HTMLForExportWithStyles:YES highlighting:YES];

    XCTAssertEqual(
        [self mp_occurrencesOfSubstring:@"mermaid.initialize("
                               inString:html],
        (NSUInteger)1,
        @"Mermaid init script should be embedded exactly once when "
        @"highlighting is also on, guarding against double inclusion");
}

- (void)testRendererExportMermaidAndGraphvizWithHighlightingOnIncludedOnce
{
    self.delegate.mermaid = YES;
    self.delegate.graphviz = YES;
    self.delegate.extensions = HOEDOWN_EXT_FENCED_CODE;
    self.dataSource.markdown = @"```mermaid\ngraph TD;\n    A-->B;\n```\n\n"
                               @"```dot\ndigraph G { A -> B }\n```";

    [self.renderer parseMarkdown:self.dataSource.markdown];
    NSString *html =
        [self.renderer HTMLForExportWithStyles:YES highlighting:YES];

    XCTAssertEqual(
        [self mp_occurrencesOfSubstring:@"mermaid.initialize("
                               inString:html],
        (NSUInteger)1,
        @"Mermaid init script should appear exactly once");
    XCTAssertEqual(
        [self mp_occurrencesOfSubstring:@"function doGraphviz(engine) {"
                               inString:html],
        (NSUInteger)1,
        @"Graphviz init script should appear exactly once");
}

- (void)testRendererExportWithDiagramsDisabledOmitsBothScripts
{
    self.delegate.mermaid = NO;
    self.delegate.graphviz = NO;
    self.delegate.extensions = HOEDOWN_EXT_FENCED_CODE;
    self.dataSource.markdown = @"```mermaid\ngraph TD;\n    A-->B;\n```\n\n"
                               @"```dot\ndigraph G { A -> B }\n```";

    [self.renderer parseMarkdown:self.dataSource.markdown];
    NSString *html =
        [self.renderer HTMLForExportWithStyles:YES highlighting:NO];

    XCTAssertFalse([html containsString:@"mermaid.initialize("],
                   @"Mermaid script should not be embedded when Mermaid is "
                   @"disabled");
    XCTAssertFalse([html containsString:@"function doGraphviz(engine) {"],
                   @"Graphviz script should not be embedded when Graphviz "
                   @"is disabled");
}

- (void)testRendererExportMermaidPresentWithoutStylesAndHighlightingOff
{
    self.delegate.mermaid = YES;
    self.delegate.extensions = HOEDOWN_EXT_FENCED_CODE;
    self.dataSource.markdown = @"```mermaid\ngraph TD;\n    A-->B;\n```";

    [self.renderer parseMarkdown:self.dataSource.markdown];
    NSString *html = [self.renderer HTMLForExportWithStyles:NO highlighting:NO];

    XCTAssertTrue([html containsString:@"mermaid.initialize("],
                  @"Mermaid init script should be embedded independent of "
                  @"the withStyles option");
}

- (void)testRendererExportGraphvizPresentWithoutStylesAndHighlightingOff
{
    self.delegate.graphviz = YES;
    self.delegate.extensions = HOEDOWN_EXT_FENCED_CODE;
    self.dataSource.markdown = @"```dot\ndigraph G { A -> B }\n```";

    [self.renderer parseMarkdown:self.dataSource.markdown];
    NSString *html = [self.renderer HTMLForExportWithStyles:NO highlighting:NO];

    XCTAssertTrue([html containsString:@"function doGraphviz(engine) {"],
                  @"Graphviz init script should be embedded independent of "
                  @"the withStyles option");
}

- (void)testRendererExportMermaidWithMathJaxAndHighlightingOff
{
    self.delegate.mermaid = YES;
    self.delegate.mathJax = YES;
    self.delegate.extensions = HOEDOWN_EXT_FENCED_CODE;
    self.dataSource.markdown = @"Inline $x^2$\n\n"
                               @"```mermaid\ngraph TD;\n    A-->B;\n```";

    [self.renderer parseMarkdown:self.dataSource.markdown];
    NSString *html =
        [self.renderer HTMLForExportWithStyles:YES highlighting:NO];

    XCTAssertTrue([html containsString:@"mermaid.initialize("],
                  @"Mermaid init script should be embedded even when "
                  @"MathJax is also enabled and highlighting is off");
    XCTAssertTrue([html containsString:@"MathJax.Hub.Config("],
                  @"MathJax init script should still be embedded alongside "
                  @"Mermaid");
}


#pragma mark - TOC Rendering Tests

- (void)testRendererWithTOCEnabled
{
    self.delegate.renderTOC = YES;
    self.dataSource.markdown = @"# First\n\n## Second\n\n### Third\n\nContent here.";

    [self.renderer parseMarkdown:self.dataSource.markdown];
    NSString *html =
        [self.renderer HTMLForExportWithStyles:YES highlighting:NO];

    XCTAssertNotNil(html, @"Should render with TOC");
}

- (void)testRendererTOCWithNoHeadings
{
    self.delegate.renderTOC = YES;
    self.dataSource.markdown = @"Just a paragraph with no headings.";

    [self.renderer parseMarkdown:self.dataSource.markdown];
    NSString *html =
        [self.renderer HTMLForExportWithStyles:YES highlighting:NO];

    XCTAssertNotNil(html, @"Should handle TOC with no headings");
}

// The generated list replaces the [TOC] paragraph as literal text: "$" and
// "\" in a heading are not regular expression template syntax.
- (void)testRendererTOCKeepsDollarSignsInHeadings
{
    self.delegate.renderTOC = YES;
    self.dataSource.markdown =
        @"[TOC]\n\n## Budget: $500\n\n## Cost $0 and $1";

    [self.renderer parseMarkdown:self.dataSource.markdown];
    NSString *html =
        [self.renderer HTMLForExportWithStyles:NO highlighting:NO];

    XCTAssertTrue([html containsString:
                      @"<a href=\"#budget-500\">Budget: $500</a>"],
                  @"TOC entry should keep \"$500\". Got: %@", html);
    XCTAssertTrue([html containsString:
                      @"<a href=\"#cost-0-and-1\">Cost $0 and $1</a>"],
                  @"TOC entry should keep \"$0\" and \"$1\". Got: %@", html);
    XCTAssertFalse([html containsString:@"[TOC]"],
                   @"The [TOC] paragraph should be replaced. Got: %@", html);
}

- (void)testRendererTOCKeepsBackslashesInHeadings
{
    self.delegate.renderTOC = YES;
    self.dataSource.markdown = @"[TOC]\n\n## C:\\Temp\\new";

    [self.renderer parseMarkdown:self.dataSource.markdown];
    NSString *html =
        [self.renderer HTMLForExportWithStyles:NO highlighting:NO];

    XCTAssertTrue([html containsString:
                      @"<a href=\"#ctempnew\">C:\\Temp\\new</a>"],
                  @"TOC entry should keep the backslashes. Got: %@", html);
}


#pragma mark - Front Matter Tests

- (void)testRendererWithFrontMatter
{
    self.delegate.detectFrontMatter = YES;
    self.dataSource.markdown = @"---\ntitle: Test\nauthor: Me\n---\n\n# Content";

    [self.renderer parseMarkdown:self.dataSource.markdown];
    NSString *html = [self.renderer HTMLForExportWithStyles:NO highlighting:NO];

    XCTAssertNotNil(html, @"Should handle YAML front matter");
}

- (void)testRendererWithInvalidFrontMatter
{
    self.delegate.detectFrontMatter = YES;
    self.dataSource.markdown = @"---\ninvalid: yaml: content:\n---\n\n# Content";

    XCTAssertNoThrow({
        [self.renderer parseMarkdown:self.dataSource.markdown];
        NSString *html = [self.renderer HTMLForExportWithStyles:NO highlighting:NO];
        XCTAssertNotNil(html, @"Should handle invalid front matter");
    }, @"Should not crash on invalid front matter");
}

- (void)testRendererWithFrontMatterDoesNotRenderHTMLTable
{
    self.delegate.detectFrontMatter = YES;
    self.dataSource.markdown = @"---\ntitle: Test\nauthor: Me\n---\n\n# Content";

    [self.renderer parseMarkdown:self.dataSource.markdown];
    NSString *html = [self.renderer currentHtml];

    XCTAssertFalse([html containsString:@"<table"],
                   @"Front matter should NOT be rendered as HTML table");
    XCTAssertTrue([html containsString:@"Content"],
                  @"Markdown content after front matter should still render");
}

- (void)testRendererWithFrontMatterHidesFromPreview
{
    self.delegate.detectFrontMatter = YES;
    self.dataSource.markdown = @"---\ntitle: My Document\ntags: [a, b]\n---\n\n# Hello";

    [self.renderer parseMarkdown:self.dataSource.markdown];
    NSString *html = [self.renderer currentHtml];

    XCTAssertFalse([html containsString:@"My Document"],
                   @"Front matter content should not appear in preview");
    XCTAssertFalse([html containsString:@"tags"],
                   @"Front matter keys should not appear in preview");
    XCTAssertTrue([html containsString:@"Hello"],
                  @"Content after front matter should render");
}

- (void)testRendererWithFrontMatterOffRendersAsMarkdown
{
    self.delegate.detectFrontMatter = NO;
    self.dataSource.markdown = @"---\ntitle: Test\n---\n\n# Content";

    [self.renderer parseMarkdown:self.dataSource.markdown];
    NSString *html = [self.renderer currentHtml];

    XCTAssertTrue([html containsString:@"Content"],
                  @"Content should render when frontmatter detection is off");
}

- (void)testRendererFrontMatterTrailingNewlineConsumed
{
    self.delegate.detectFrontMatter = YES;
    self.dataSource.markdown = @"---\ntitle: Test\n---\n# Direct heading";

    [self.renderer parseMarkdown:self.dataSource.markdown];
    NSString *html = [self.renderer currentHtml];

    XCTAssertTrue([html containsString:@"<h1"],
                  @"Heading immediately after frontmatter should render as h1");
    XCTAssertFalse([html containsString:@"<table"],
                   @"Should not contain front matter table");
}

- (void)testRendererWithInvalidFrontMatterStillHidesFromPreview
{
    self.delegate.detectFrontMatter = YES;
    self.dataSource.markdown = @"---\ninvalid: yaml: content:\n---\n\n# Content";

    [self.renderer parseMarkdown:self.dataSource.markdown];
    NSString *html = [self.renderer currentHtml];

    XCTAssertFalse([html containsString:@"invalid"],
                   @"Invalid front matter should not appear in preview");
    XCTAssertTrue([html containsString:@"Content"],
                  @"Content after invalid front matter should render");
}

- (void)testRendererWithHTMLTitleInFrontMatterStillRendersBody
{
    self.delegate.detectFrontMatter = YES;
    self.dataSource.markdown =
        @"---\ntitle: <title>Hidden</title>\n---\n\n# Visible Body";

    [self.renderer parseMarkdown:self.dataSource.markdown];
    NSString *html = [self.renderer currentHtml];

    XCTAssertFalse([html containsString:@"Hidden"],
                   @"Front matter HTML values should not appear in preview");
    XCTAssertTrue([html containsString:@"Visible Body"],
                  @"Body should render after front matter containing HTML tags");
}


#pragma mark - Issue #254: Lists After Paragraphs

/**
 * Tests for Issue #254: Lists immediately following paragraphs should render
 * correctly without requiring a blank line (CommonMark/GFM behavior).
 *
 * NOTE: The simple regex fix has known edge cases:
 * - Lists inside fenced code blocks are left as written only when the fences
 *   are at the margin and pair cleanly
 * - Blockquotes may need special handling
 * These edge cases are intentionally not addressed for simplicity.
 */

- (void)testUnorderedListAfterParagraph_Hyphen
{
    self.dataSource.markdown = @"Text here:\n- Item 1\n- Item 2";

    [self.renderer parseMarkdown:self.dataSource.markdown];
    NSString *html = [self.renderer HTMLForExportWithStyles:NO highlighting:NO];

    XCTAssertTrue([html containsString:@"<ul>"],
                  @"Should render unordered list with hyphen after paragraph");
    XCTAssertTrue([html containsString:@"<li>Item 1</li>"],
                  @"Should contain list items");
}

- (void)testUnorderedListAfterParagraph_Asterisk
{
    self.dataSource.markdown = @"Text here:\n* Item 1\n* Item 2";

    [self.renderer parseMarkdown:self.dataSource.markdown];
    NSString *html = [self.renderer HTMLForExportWithStyles:NO highlighting:NO];

    XCTAssertTrue([html containsString:@"<ul>"],
                  @"Should render unordered list with asterisk after paragraph");
}

- (void)testUnorderedListAfterParagraph_Plus
{
    self.dataSource.markdown = @"Text here:\n+ Item 1\n+ Item 2";

    [self.renderer parseMarkdown:self.dataSource.markdown];
    NSString *html = [self.renderer HTMLForExportWithStyles:NO highlighting:NO];

    XCTAssertTrue([html containsString:@"<ul>"],
                  @"Should render unordered list with plus after paragraph");
}

- (void)testOrderedListAfterParagraph
{
    self.dataSource.markdown = @"My list:\n1. First\n2. Second";

    [self.renderer parseMarkdown:self.dataSource.markdown];
    NSString *html = [self.renderer HTMLForExportWithStyles:NO highlighting:NO];

    XCTAssertTrue([html containsString:@"<ol>"],
                  @"Should render ordered list after paragraph");
    XCTAssertTrue([html containsString:@"<li>First</li>"],
                  @"Should contain list items");
}

- (void)testListWithBlankLineStillWorks
{
    // Regression test: existing behavior must be preserved
    self.dataSource.markdown = @"Text here:\n\n- Item 1\n- Item 2";

    [self.renderer parseMarkdown:self.dataSource.markdown];
    NSString *html = [self.renderer HTMLForExportWithStyles:NO highlighting:NO];

    XCTAssertTrue([html containsString:@"<ul>"],
                  @"Lists with blank lines should still work");
}

- (void)testListAfterParagraphWithoutColon
{
    // Lists should work after any paragraph, not just ones ending with colon
    self.dataSource.markdown = @"This is a paragraph without colon\n- Item 1\n- Item 2";

    [self.renderer parseMarkdown:self.dataSource.markdown];
    NSString *html = [self.renderer HTMLForExportWithStyles:NO highlighting:NO];

    XCTAssertTrue([html containsString:@"<ul>"],
                  @"Should render list after paragraph without colon");
}

#pragma mark - Issue #37: Zero-Width Space in Fenced Code

/**
 * The Issue #37 workaround puts a zero-width space between "]" and ":" on
 * fenced code lines that Hoedown could take for a reference definition:
 * those that start, after at most three spaces, with "[id]:". In blocks
 * whose fences sit at the margin and pair cleanly, any such line qualifies;
 * elsewhere only "[id]: " (with a space) does. Other code must be rendered
 * as written.
 */

- (NSString *)fencedCodeHTMLForMarkdown:(NSString *)markdown
{
    self.delegate.extensions = HOEDOWN_EXT_FENCED_CODE;
    self.dataSource.markdown = markdown;
    [self.renderer parseMarkdown:markdown];
    return [self.renderer currentHtml];
}

- (void)testFencedCodeHasNoZeroWidthSpaceAfterSubscript
{
    NSString *html = [self fencedCodeHTMLForMarkdown:
        @"```python\nif a[0]: x\nd = {k[1]: v}\n```\n"];

    XCTAssertTrue([html containsString:@">if a[0]: x\nd = {k[1]: v}</code>"],
                  @"Code should be rendered as written. Got: %@", html);
    XCTAssertFalse([html containsString:@"\u200B"],
                   @"Code should gain no zero-width space. Got: %@", html);
}

- (void)testFencedCodeHasNoZeroWidthSpaceInIndentedBracketLine
{
    // Four leading spaces: Hoedown does not read a reference definition.
    NSString *html = [self fencedCodeHTMLForMarkdown:
        @"```\n    [nested: string]: boolean;\n```\n"];

    XCTAssertTrue([html containsString:
                      @">    [nested: string]: boolean;</code>"],
                  @"Code should be rendered as written. Got: %@", html);
}

- (void)testFencedCodeKeepsLinesThatLookLikeReferenceDefinitions
{
    NSString *html = [self fencedCodeHTMLForMarkdown:
        @"```ts\n[key: string]: any;\n   [id: number]: string;\n```\n"];

    XCTAssertTrue([html containsString:@"[key: string]"]
                      && [html containsString:@": any;"],
                  @"Line at the margin should be rendered. Got: %@", html);
    XCTAssertTrue([html containsString:@"   [id: number]"]
                      && [html containsString:@": string;"],
                  @"Line indented by three spaces should be rendered. "
                  @"Got: %@", html);
}

- (NSString *)htmlForMarkdown:(NSString *)markdown extensions:(int)extensions
{
    self.delegate.extensions = extensions;
    self.dataSource.markdown = markdown;
    [self.renderer parseMarkdown:markdown];
    return [self.renderer currentHtml];
}

// The text of the <code> element is `code`.
- (void)assertHTML:(NSString *)html hasCode:(NSString *)code
{
    NSString *expected = [NSString stringWithFormat:@">%@</code>", code];
    XCTAssertTrue([html containsString:expected],
                  @"Code should be %@. Got: %@", code, html);
}

#pragma mark - Issue #742: Reference-Like Lines Without a Space After the Colon

- (void)testFencedCodeKeepsReferenceLineWithoutSpace
{
    NSString *html = [self fencedCodeHTMLForMarkdown:@"```ts\n[id]:x\n```\n"];
    [self assertHTML:html hasCode:@"[id]\u200B:x"];
}

- (void)testFencedCodeKeepsReferenceLineWithTabAfterColon
{
    NSString *html = [self fencedCodeHTMLForMarkdown:@"```\n[id]:\tx\n```\n"];
    [self assertHTML:html hasCode:@"[id]\u200B:  x"];
}

- (void)testFencedCodeKeepsReferenceLineWithColonAtEndOfLine
{
    NSString *html = [self fencedCodeHTMLForMarkdown:
        @"```ts\n[key: string]:\n  number;\n```\n"];
    [self assertHTML:html hasCode:@"[key: string]\u200B:\n  number;"];
}

- (void)testFencedCodeKeepsFootnoteLineWithoutSpace
{
    NSString *html = [self htmlForMarkdown:@"```\n[^1]:text\n```\n"
                                extensions:HOEDOWN_EXT_FENCED_CODE
                                           | HOEDOWN_EXT_FOOTNOTES];
    [self assertHTML:html hasCode:@"[^1]\u200B:text"];
}

- (void)testReferenceDefinitionWithoutSpaceStillWorksOutsideTrustedFence
{
    NSString *md = @"- Step\n\n  ```\n  make\n  ```\n\n"
                   @"See [docs].\n\n[docs]:http://example.com\n\n```\nx\n```\n";
    NSString *html = [self htmlForMarkdown:md
                                extensions:HOEDOWN_EXT_FENCED_CODE
                                           | HOEDOWN_EXT_FOOTNOTES];

    XCTAssertTrue([html containsString:
                      @"<a href=\"http://example.com\">docs</a>"],
                  @"Reference should link. Got: %@", html);
}

#pragma mark - Issue #743: Footnote Reference Before a Link

- (void)testLinkAfterFootnoteReference
{
    NSString *md = @"Text[^1] [link] here.\n\n[^1]: note\n"
                   @"[link]: http://example.com\n";
    NSString *html = [self htmlForMarkdown:md
                                extensions:HOEDOWN_EXT_FOOTNOTES];

    XCTAssertTrue([html containsString:
                      @"<a href=\"http://example.com\">link</a> here."],
                  @"Link should render. Got: %@", html);
    XCTAssertFalse([html containsString:@"<a href=\"http://example.com\"></a>"],
                   @"Link text should not be empty. Got: %@", html);
    XCTAssertTrue([html containsString:@"id=\"fnref1\""],
                  @"Footnote reference should render. Got: %@", html);
}

- (void)testLinkAfterBracketCaretWithFootnotesOff
{
    NSString *md = @"Text[^1] [link] here.\n\n[^1]: note\n"
                   @"[link]: http://example.com\n";
    NSString *html = [self htmlForMarkdown:md extensions:0];

    XCTAssertTrue([html containsString:
                      @"<a href=\"http://example.com\">link</a> here."],
                  @"Link should render. Got: %@", html);
}

#pragma mark - Issue #699: Fenced Code Left as Written

- (void)testFencedDiffKeepsListLikeLines
{
    NSString *html = [self fencedCodeHTMLForMarkdown:
        @"```diff\n context\n- removed\n+ added\n```\n"];
    [self assertHTML:html hasCode:@" context\n- removed\n+ added"];
}

- (void)testFencedYAMLKeepsListLikeLines
{
    NSString *html = [self fencedCodeHTMLForMarkdown:
        @"```yaml\nitems:\n- a\n- b\n```\n"];
    [self assertHTML:html hasCode:@"items:\n- a\n- b"];
}

- (void)testFencedCodeKeepsListLineAtStart
{
    NSString *html = [self fencedCodeHTMLForMarkdown:@"```\n- first\n```\n"];
    [self assertHTML:html hasCode:@"- first"];
}

- (void)testFencedCodeKeepsTabAfterListMarker
{
    NSString *html = [self fencedCodeHTMLForMarkdown:
        @"```\nx\n-\ttab\n```\n"];
    [self assertHTML:html hasCode:@"x\n-   tab"];
}

- (void)testFencedCodeKeepsOrderedListLine
{
    NSString *html = [self fencedCodeHTMLForMarkdown:
        @"```\nSteps\n1. one\n```\n"];
    [self assertHTML:html hasCode:@"Steps\n1. one"];
}

- (void)testFencedCodeAfterTextKeepsNoTrailingBlankLine
{
    NSString *html = [self fencedCodeHTMLForMarkdown:
        @"First block:\n```javascript\nconst x = 42;\n```\nSecond block:\n"];
    [self assertHTML:html hasCode:@"const x = 42;"];
    XCTAssertTrue([html containsString:@"<p>Second block:</p>"],
                  @"Text after the block should be a paragraph. Got: %@", html);
}

- (void)testTildeFenceKeepsInnerBacktickFences
{
    NSString *html = [self fencedCodeHTMLForMarkdown:
        @"~~~\ntext\n```js\ncode\n```\n~~~\n"];
    [self assertHTML:html hasCode:@"text\n```js\ncode\n```"];
}

- (void)testLongFenceKeepsInnerFenceAndListLines
{
    NSString *html = [self fencedCodeHTMLForMarkdown:
        @"````\n```\n- a\n```\n````\nText\n- real\n"];
    [self assertHTML:html hasCode:@"```\n- a\n```"];
    XCTAssertTrue([html containsString:@"<li>real</li>"],
                  @"List after the block should render. Got: %@", html);
}

- (void)testListWithFenceInListItemKeepsListFixes
{
    NSString *md = @"- ```sh\n  make\n  ```\n\nNext steps:\n- Install\n"
                   @"- Run:\n\n  ```\n  ./run\n  ```\n";
    NSString *html = [self fencedCodeHTMLForMarkdown:md];

    XCTAssertTrue([html containsString:@"<p>Next steps:</p>"],
                  @"List should be split from its paragraph. Got: %@", html);
    XCTAssertTrue([html containsString:@"<li>Install</li>"],
                  @"List should render. Got: %@", html);
}

- (void)testListsAroundFencedCodeKeepListFixes
{
    NSString *md = @"Text here:\n- Item 1\n- Item 2\n\n```\ncode\n```\n"
                   @"My list:\n1. First\n2. Second\n";
    NSString *html = [self fencedCodeHTMLForMarkdown:md];

    XCTAssertTrue([html containsString:@"<li>Item 2</li>"],
                  @"First list should render. Got: %@", html);
    XCTAssertTrue([html containsString:@"<p>My list:</p>"],
                  @"Second list should be split from its paragraph. Got: %@",
                  html);
    XCTAssertTrue([html containsString:@"<li>Second</li>"],
                  @"Second list should render. Got: %@", html);
    [self assertHTML:html hasCode:@"code"];
}

- (void)testMarginFenceClosingListItemFenceKeepsLaterListFixes
{
    NSString *md = @"- a\n\n  ```\n  code\n```\n\nSteps:\n- a\n- b\n\n"
                   @"```diff\n- x\n```\n";
    NSString *html = [self fencedCodeHTMLForMarkdown:md];

    XCTAssertTrue([html containsString:@"<p>Steps:</p>"],
                  @"List should be split from its paragraph. Got: %@", html);
    XCTAssertTrue([html containsString:@"<li>b</li>"],
                  @"List should render. Got: %@", html);
}

- (void)testBareFenceInsideParagraphKeepsLaterListFixes
{
    NSString *html = [self fencedCodeHTMLForMarkdown:
        @"Intro:\n```\n\nSteps:\n- a\n```\n"];

    XCTAssertTrue([html containsString:@"<ul>"],
                  @"List should render. Got: %@", html);
}

- (void)testListFixesApplyBetweenBackticksWithFencedCodeOff
{
    NSString *html = [self htmlForMarkdown:@"```\nSteps:\n- a\n- b\n```\n"
                                extensions:0];

    XCTAssertTrue([html containsString:@"<li>a</li>"],
                  @"List should render. Got: %@", html);
}

@end
