//
//  MPMarkdownRenderingTests.m
//  MacDown 3000
//
//  Created for Issue #58 (expanded from original Issue #89)
//  Copyright (c) 2025 Tzu-ping Chung. All rights reserved.
//

#import <XCTest/XCTest.h>
#import <hoedown/document.h>
#import "MPRendererTestHelpers.h"
#import "hoedown_html_patch.h"
#import "MPDocument.h"
#import "MPPreferences.h"
#import "MPEditorView.h"

@interface MPDocument (UnderlineTesting)
@property (nonatomic, weak) MPEditorView *editor;
- (IBAction)toggleUnderline:(id)sender;
@end
#import "MPPreferences.h"

// Uncomment to regenerate golden files
// #define REGENERATE_GOLDEN_FILES


#pragma mark - Test Class

@interface MPMarkdownRenderingTests : XCTestCase
@property (nonatomic, strong) NSBundle *bundle;
@property (nonatomic, strong) MPRenderer *renderer;
@property (nonatomic, strong) MPMockRendererDataSource *dataSource;
@property (nonatomic, strong) MPMockRendererDelegate *delegate;
@end


@implementation MPMarkdownRenderingTests

- (void)setUp
{
    [super setUp];
    self.bundle = [NSBundle bundleForClass:[self class]];

    // Create mock data source and delegate
    self.dataSource = [[MPMockRendererDataSource alloc] init];
    self.delegate = [[MPMockRendererDelegate alloc] init];

    // Create renderer and wire it up
    self.renderer = [[MPRenderer alloc] init];
    self.renderer.dataSource = self.dataSource;
    self.renderer.delegate = self.delegate;
}

- (void)tearDown
{
    self.renderer = nil;
    self.dataSource = nil;
    self.delegate = nil;
    self.bundle = nil;
    [super tearDown];
}

#pragma mark - Helper Methods

/**
 * Load a fixture file from the MacDownTests/Fixtures/ subdirectory.
 */
- (NSString *)loadFixture:(NSString *)name withExtension:(NSString *)ext
{
    NSURL *url = [self.bundle URLForResource:name
                               withExtension:ext
                                subdirectory:@"Fixtures"];
    if (!url) {
        return nil;
    }

    NSError *error = nil;
    NSString *content = [NSString stringWithContentsOfURL:url
                                                 encoding:NSUTF8StringEncoding
                                                    error:&error];
    if (error) {
        NSLog(@"Error loading fixture %@.%@: %@", name, ext, error);
        return nil;
    }

    return content;
}

/**
 * Render markdown through MPRenderer (MacDown's actual rendering code).
 * This calls parseMarkdown directly for synchronous testing.
 */
- (NSString *)renderMarkdown:(NSString *)markdown
              withExtensions:(int)extFlags
               rendererFlags:(int)rendFlags
{
    // Configure the delegate with the desired flags
    self.delegate.extensions = extFlags;
    self.renderer.rendererFlags = rendFlags;

    // Set the markdown content in the data source
    self.dataSource.markdown = markdown;

    // Parse the markdown synchronously (for testing)
    [self.renderer parseMarkdown:markdown];

    // Return the rendered HTML
    return [self.renderer currentHtml];
}

/**
 * Verify rendering against a golden file.
 * Loads <name>.md, renders it, and compares with <name>.html.
 * If REGENERATE_GOLDEN_FILES is defined, writes the output instead of comparing.
 */
- (void)verifyGoldenFile:(NSString *)name
          withExtensions:(int)extFlags
           rendererFlags:(int)rendFlags
{
    // Load input markdown
    NSString *input = [self loadFixture:name withExtension:@"md"];
    XCTAssertNotNil(input, @"Failed to load input fixture: %@.md", name);

    // Render the markdown
    NSString *actual = [self renderMarkdown:input
                             withExtensions:extFlags
                              rendererFlags:rendFlags];
    XCTAssertNotNil(actual, @"Rendering produced nil output for: %@", name);

#ifdef REGENERATE_GOLDEN_FILES
    // Regenerate mode: write the output to the golden file
    NSString *fixturePath = [[self.bundle resourcePath]
                             stringByAppendingPathComponent:@"Fixtures"];
    NSString *goldenPath = [fixturePath stringByAppendingPathComponent:
                            [NSString stringWithFormat:@"%@.html", name]];

    NSError *error = nil;
    [actual writeToFile:goldenPath
             atomically:YES
               encoding:NSUTF8StringEncoding
                  error:&error];

    if (error) {
        XCTFail(@"Failed to write golden file %@.html: %@", name, error);
    } else {
        NSLog(@"Regenerated golden file: %@.html", name);
    }
#else
    // Normal mode: compare with expected output
    NSString *expected = [self loadFixture:name withExtension:@"html"];
    XCTAssertNotNil(expected, @"Failed to load expected fixture: %@.html", name);

    XCTAssertEqualObjects(actual, expected,
                          @"Rendered output doesn't match golden file: %@", name);
#endif
}

#pragma mark - Basic Markdown Tests

- (void)testBasicHeaders
{
    int extFlags = 0;  // No extensions needed for basic headers
    int rendFlags = 0;

    [self verifyGoldenFile:@"basic"
            withExtensions:extFlags
             rendererFlags:rendFlags];
}

- (void)testEmphasis
{
    int extFlags = 0;
    int rendFlags = 0;

    [self verifyGoldenFile:@"emphasis"
            withExtensions:extFlags
             rendererFlags:rendFlags];
}

- (void)testLinks
{
    int extFlags = 0;
    int rendFlags = 0;

    [self verifyGoldenFile:@"links"
            withExtensions:extFlags
             rendererFlags:rendFlags];
}

- (void)testImages
{
    int extFlags = 0;
    int rendFlags = 0;

    [self verifyGoldenFile:@"images"
            withExtensions:extFlags
             rendererFlags:rendFlags];
}

#pragma mark - Code Block Tests

- (void)testCodeInline
{
    int extFlags = 0;
    int rendFlags = 0;

    [self verifyGoldenFile:@"code-inline"
            withExtensions:extFlags
             rendererFlags:rendFlags];
}

- (void)testCodeFenced
{
    // Fenced code blocks require the FENCED_CODE extension
    int extFlags = HOEDOWN_EXT_FENCED_CODE;
    int rendFlags = 0;

    [self verifyGoldenFile:@"code-fenced"
            withExtensions:extFlags
             rendererFlags:rendFlags];
}

- (void)testCodeLanguages
{
    // Test fenced code blocks with language tags
    // MacDown adds Prism CSS classes like "language-python"
    int extFlags = HOEDOWN_EXT_FENCED_CODE;
    int rendFlags = HOEDOWN_HTML_BLOCKCODE_INFORMATION;

    [self verifyGoldenFile:@"code-languages"
            withExtensions:extFlags
             rendererFlags:rendFlags];
}

#pragma mark - List Tests

- (void)testListsUnordered
{
    int extFlags = 0;
    int rendFlags = 0;

    [self verifyGoldenFile:@"lists-unordered"
            withExtensions:extFlags
             rendererFlags:rendFlags];
}

- (void)testListsOrdered
{
    int extFlags = 0;
    int rendFlags = 0;

    [self verifyGoldenFile:@"lists-ordered"
            withExtensions:extFlags
             rendererFlags:rendFlags];
}

- (void)testListsNested
{
    int extFlags = 0;
    int rendFlags = 0;

    [self verifyGoldenFile:@"lists-nested"
            withExtensions:extFlags
             rendererFlags:rendFlags];
}

#pragma mark - GFM Tests

- (void)testTables
{
    // Tables require the TABLES extension
    int extFlags = HOEDOWN_EXT_TABLES;
    int rendFlags = 0;

    [self verifyGoldenFile:@"tables"
            withExtensions:extFlags
             rendererFlags:rendFlags];
}

- (void)testTaskLists
{
    // Task lists are MacDown's custom rendering feature
    int extFlags = 0;
    int rendFlags = HOEDOWN_HTML_USE_TASK_LIST;

    [self verifyGoldenFile:@"task-lists"
            withExtensions:extFlags
             rendererFlags:rendFlags];
}

#pragma mark - Interactive Checkbox Tests (Issue #269)

/**
 * Test that checkboxes include data-checkbox-index attributes for interactivity.
 * Related to GitHub issue #269.
 */
- (void)testCheckboxHasDataIndex
{
    self.delegate.extensions = 0;
    self.renderer.rendererFlags = HOEDOWN_HTML_USE_TASK_LIST;
    self.dataSource.markdown = @"- [ ] Task one\n- [x] Task two";

    [self.renderer parseMarkdown:self.dataSource.markdown];
    NSString *html = [self.renderer currentHtml];

    XCTAssertTrue([html containsString:@"data-checkbox-index=\"0\""],
                  @"First checkbox should have index 0");
    XCTAssertTrue([html containsString:@"data-checkbox-index=\"1\""],
                  @"Second checkbox should have index 1");
}

- (void)testUppercaseCheckedCheckboxHasDataIndex
{
    self.delegate.extensions = 0;
    self.renderer.rendererFlags = HOEDOWN_HTML_USE_TASK_LIST;
    self.dataSource.markdown = @"- [X] Done";

    [self.renderer parseMarkdown:self.dataSource.markdown];
    NSString *html = [self.renderer currentHtml];

    XCTAssertTrue([html containsString:@"<input type=\"checkbox\" checked data-checkbox-index=\"0\">"],
                  @"Uppercase checked task-list markers should render as checked checkboxes");
}

/**
 * Test that multiple checkboxes get sequential indices.
 * Related to GitHub issue #269.
 */
- (void)testMultipleCheckboxesHaveSequentialIndices
{
    self.delegate.extensions = 0;
    self.renderer.rendererFlags = HOEDOWN_HTML_USE_TASK_LIST;
    self.dataSource.markdown = @"- [ ] First\n- [x] Second\n- [ ] Third\n- [x] Fourth";

    [self.renderer parseMarkdown:self.dataSource.markdown];
    NSString *html = [self.renderer currentHtml];

    XCTAssertTrue([html containsString:@"data-checkbox-index=\"0\""],
                  @"First checkbox should have index 0");
    XCTAssertTrue([html containsString:@"data-checkbox-index=\"1\""],
                  @"Second checkbox should have index 1");
    XCTAssertTrue([html containsString:@"data-checkbox-index=\"2\""],
                  @"Third checkbox should have index 2");
    XCTAssertTrue([html containsString:@"data-checkbox-index=\"3\""],
                  @"Fourth checkbox should have index 3");
}

/**
 * Test that nested checkboxes maintain correct sequential indices.
 * Related to GitHub issue #269.
 */
- (void)testNestedCheckboxesHaveCorrectIndices
{
    self.delegate.extensions = 0;
    self.renderer.rendererFlags = HOEDOWN_HTML_USE_TASK_LIST;
    self.dataSource.markdown = @"- [ ] Parent\n  - [x] Child 1\n  - [ ] Child 2\n- [x] Another parent";

    [self.renderer parseMarkdown:self.dataSource.markdown];
    NSString *html = [self.renderer currentHtml];

    // Indices should be sequential regardless of nesting
    XCTAssertTrue([html containsString:@"data-checkbox-index=\"0\""],
                  @"Parent checkbox should have index 0");
    XCTAssertTrue([html containsString:@"data-checkbox-index=\"1\""],
                  @"First child checkbox should have index 1");
    XCTAssertTrue([html containsString:@"data-checkbox-index=\"2\""],
                  @"Second child checkbox should have index 2");
    XCTAssertTrue([html containsString:@"data-checkbox-index=\"3\""],
                  @"Another parent checkbox should have index 3");
}

/**
 * Test that regular list items don't get checkbox indices.
 * Related to GitHub issue #269.
 */
- (void)testMixedListsOnlyTaskItemsGetIndices
{
    self.delegate.extensions = 0;
    self.renderer.rendererFlags = HOEDOWN_HTML_USE_TASK_LIST;
    self.dataSource.markdown = @"- Regular item\n- [ ] Task item\n- Another regular\n- [x] Another task";

    [self.renderer parseMarkdown:self.dataSource.markdown];
    NSString *html = [self.renderer currentHtml];

    // Only task items should have indices (0 and 1)
    XCTAssertTrue([html containsString:@"data-checkbox-index=\"0\""],
                  @"First task item should have index 0");
    XCTAssertTrue([html containsString:@"data-checkbox-index=\"1\""],
                  @"Second task item should have index 1");
    // Should not have index 2 (only 2 checkboxes)
    XCTAssertFalse([html containsString:@"data-checkbox-index=\"2\""],
                   @"Should only have indices 0 and 1 for the two checkboxes");
}

/**
 * Test that numbered task lists get checkbox indices.
 * Related to GitHub issue #269.
 */
- (void)testNumberedTaskListsGetIndices
{
    self.delegate.extensions = 0;
    self.renderer.rendererFlags = HOEDOWN_HTML_USE_TASK_LIST;
    self.dataSource.markdown = @"1. [ ] First task\n2. [x] Second task\n3. [ ] Third task";

    [self.renderer parseMarkdown:self.dataSource.markdown];
    NSString *html = [self.renderer currentHtml];

    XCTAssertTrue([html containsString:@"data-checkbox-index=\"0\""],
                  @"First numbered task should have index 0");
    XCTAssertTrue([html containsString:@"data-checkbox-index=\"1\""],
                  @"Second numbered task should have index 1");
    XCTAssertTrue([html containsString:@"data-checkbox-index=\"2\""],
                  @"Third numbered task should have index 2");
}

/**
 * Test that an uppercase [X] checkbox renders as a checked checkbox, matching
 * the GFM spec. Related to GitHub issue #369.
 */
- (void)testUppercaseCheckboxRendersChecked
{
    self.delegate.extensions = 0;
    self.renderer.rendererFlags = HOEDOWN_HTML_USE_TASK_LIST;
    self.dataSource.markdown = @"- [X] Capital X task";

    [self.renderer parseMarkdown:self.dataSource.markdown];
    NSString *html = [self.renderer currentHtml];

    XCTAssertTrue([html containsString:@"task-list-item"],
                  @"Uppercase [X] should render as a task-list item, not plain text");
    XCTAssertTrue([html containsString:@"checked"],
                  @"Uppercase [X] should render as a checked checkbox");
    XCTAssertFalse([html containsString:@"[X]"],
                   @"Uppercase [X] should not appear as literal text");
}

/**
 * Test that [x] and [X] share a single sequential index space, so the rendered
 * data-checkbox-index values stay aligned with the editor-side toggle logic.
 * Related to GitHub issue #369.
 */
- (void)testMixedCaseCheckboxesShareIndexSpace
{
    self.delegate.extensions = 0;
    self.renderer.rendererFlags = HOEDOWN_HTML_USE_TASK_LIST;
    self.dataSource.markdown = @"- [ ] Lower unchecked\n- [X] Capital checked\n- [x] Lower checked";

    [self.renderer parseMarkdown:self.dataSource.markdown];
    NSString *html = [self.renderer currentHtml];

    XCTAssertTrue([html containsString:@"data-checkbox-index=\"0\""],
                  @"First checkbox should have index 0");
    XCTAssertTrue([html containsString:@"data-checkbox-index=\"1\""],
                  @"Uppercase [X] checkbox should take the next sequential index 1");
    XCTAssertTrue([html containsString:@"data-checkbox-index=\"2\""],
                  @"Third checkbox should have index 2");
}

#pragma mark - Indeterminate Task List Tests

/**
 * Test that the [-] marker renders as a task-list item tagged for the
 * indeterminate state, rather than as literal text.
 * See https://github.com/orgs/community/discussions/19199.
 */
- (void)testIndeterminateCheckboxRendersAsTaskListItem
{
    self.delegate.extensions = 0;
    self.renderer.rendererFlags = HOEDOWN_HTML_USE_TASK_LIST;
    self.dataSource.markdown = @"- [-] Partly done";

    [self.renderer parseMarkdown:self.dataSource.markdown];
    NSString *html = [self.renderer currentHtml];

    XCTAssertTrue([html containsString:@"<li class=\"task-list-item\">"],
                  @"[-] should render as a task-list item");
    XCTAssertTrue([html containsString:@"data-checkbox-state=\"indeterminate\""],
                  @"[-] should be tagged for the indeterminate state");
    XCTAssertFalse([html containsString:@"[-]"],
                   @"The [-] marker should not appear as literal text");
}

/**
 * Test that the indeterminate state is not confused with the checked state:
 * no `checked` attribute may be emitted, since that is what tasklist.js keys
 * the DOM `indeterminate` property off.
 * See https://github.com/orgs/community/discussions/19199.
 */
- (void)testIndeterminateCheckboxIsNotChecked
{
    self.delegate.extensions = 0;
    self.renderer.rendererFlags = HOEDOWN_HTML_USE_TASK_LIST;
    self.dataSource.markdown = @"- [-] Partly done";

    [self.renderer parseMarkdown:self.dataSource.markdown];
    NSString *html = [self.renderer currentHtml];

    XCTAssertEqualObjects(html,
                          @"<ul>\n"
                          @"<li class=\"task-list-item\"><input type=\"checkbox\""
                          @" data-checkbox-state=\"indeterminate\" data-checkbox-index=\"0\">"
                          @" Partly done\n</li>\n</ul>\n",
                          @"The indeterminate input must carry no checked attribute");
}

/**
 * Test that an indeterminate checkbox occupies an index in the same
 * depth-first index space as the other states, so preview clicks address the
 * right source line.
 * See https://github.com/orgs/community/discussions/19199.
 */
- (void)testIndeterminateCheckboxSharesIndexSpace
{
    self.delegate.extensions = 0;
    self.renderer.rendererFlags = HOEDOWN_HTML_USE_TASK_LIST;
    self.dataSource.markdown = @"- [ ] Open\n- [-] Partly done\n- [x] Done";

    [self.renderer parseMarkdown:self.dataSource.markdown];
    NSString *html = [self.renderer currentHtml];

    XCTAssertTrue([html containsString:@"<input type=\"checkbox\" data-checkbox-index=\"0\">"],
                  @"Unchecked task should have index 0");
    XCTAssertTrue([html containsString:@"<input type=\"checkbox\" data-checkbox-state=\"indeterminate\" data-checkbox-index=\"1\">"],
                  @"Indeterminate task should take index 1");
    XCTAssertTrue([html containsString:@"<input type=\"checkbox\" checked data-checkbox-index=\"2\">"],
                  @"Checked task should have index 2");
}

/**
 * Test that an indented [-] is recognized as a marker, not left as literal
 * text: the marker is matched at the start of the nested item's own text, so
 * indentation must not change how it is treated.
 * See https://github.com/orgs/community/discussions/19199.
 */
- (void)testIndentedIndeterminateCheckboxRendersAsTaskListItem
{
    self.delegate.extensions = 0;
    self.renderer.rendererFlags = HOEDOWN_HTML_USE_TASK_LIST;
    self.dataSource.markdown = @"- [ ] Parent\n  - [-] Partly done";

    [self.renderer parseMarkdown:self.dataSource.markdown];
    NSString *html = [self.renderer currentHtml];

    XCTAssertTrue([html containsString:@"data-checkbox-state=\"indeterminate\""],
                  @"An indented [-] should still render as an indeterminate task");
    XCTAssertTrue([html containsString:@"data-checkbox-index=\"1\""],
                  @"The nested indeterminate task should be the second checkbox");
    XCTAssertFalse([html containsString:@"[-]"],
                   @"An indented [-] should not survive as literal text");
}

/**
 * Test that near-miss markers are not accepted, matching the existing [] /
 * [x ] / [ x] edge cases: a dash with anything else in the brackets is not a
 * task state and must stay literal text.
 * See https://github.com/orgs/community/discussions/19199.
 */
- (void)testMalformedIndeterminateMarkersStayLiteralText
{
    self.delegate.extensions = 0;
    self.renderer.rendererFlags = HOEDOWN_HTML_USE_TASK_LIST;
    self.dataSource.markdown = @"- [- ] Trailing space\n- [--] Two dashes";

    [self.renderer parseMarkdown:self.dataSource.markdown];
    NSString *html = [self.renderer currentHtml];

    XCTAssertFalse([html containsString:@"data-checkbox-state=\"indeterminate\""],
                   @"[-] and [--] are not valid task states");
    XCTAssertFalse([html containsString:@"data-checkbox-index"],
                   @"A malformed marker must not be given a checkbox index");
    XCTAssertTrue([html containsString:@"[- ] Trailing space"],
                  @"[- ] should stay literal text");
    XCTAssertTrue([html containsString:@"[--] Two dashes"],
                  @"[--] should stay literal text");
}

- (void)testStrikethrough
{
    // Strikethrough requires the STRIKETHROUGH extension
    int extFlags = HOEDOWN_EXT_STRIKETHROUGH;
    int rendFlags = 0;

    [self verifyGoldenFile:@"strikethrough"
            withExtensions:extFlags
             rendererFlags:rendFlags];
}

- (void)testAutolinks
{
    // Autolinks require the AUTOLINK extension
    int extFlags = HOEDOWN_EXT_AUTOLINK;
    int rendFlags = 0;

    [self verifyGoldenFile:@"autolinks"
            withExtensions:extFlags
             rendererFlags:rendFlags];
}

#pragma mark - Other Tests

- (void)testBlockquotes
{
    int extFlags = 0;
    int rendFlags = 0;

    [self verifyGoldenFile:@"blockquotes"
            withExtensions:extFlags
             rendererFlags:rendFlags];
}

- (void)testHorizontalRules
{
    int extFlags = 0;
    int rendFlags = 0;

    [self verifyGoldenFile:@"horizontal-rules"
            withExtensions:extFlags
             rendererFlags:rendFlags];
}

- (void)testHorizontalRulesHiddenWhenFlagSet
{
    int extFlags = 0;
    int rendFlags = HOEDOWN_HTML_HIDE_HORIZONTAL_RULES;

    NSString *markdown = @"Before rule.\n\n---\n\nAfter rule.\n\n***\n\n___";
    NSString *html = [self renderMarkdown:markdown
                            withExtensions:extFlags
                             rendererFlags:rendFlags];

    XCTAssertFalse([html containsString:@"<hr"],
                   @"No <hr> should be emitted when HOEDOWN_HTML_HIDE_HORIZONTAL_RULES is set");
    XCTAssertTrue([html containsString:@"Before rule."], @"Surrounding text should still render");
    XCTAssertTrue([html containsString:@"After rule."], @"Surrounding text should still render");
}

- (void)testHorizontalRulesHiddenInBlockquotesAndLists
{
    int extFlags = 0;
    int rendFlags = HOEDOWN_HTML_HIDE_HORIZONTAL_RULES;

    NSString *markdown = @"> Quoted text.\n>\n> ---\n>\n> More quoted text.\n\n"
                          @"- Item one\n- ---\n- Item two";
    NSString *html = [self renderMarkdown:markdown
                            withExtensions:extFlags
                             rendererFlags:rendFlags];

    XCTAssertFalse([html containsString:@"<hr"],
                   @"No <hr> should be emitted inside blockquotes or lists");
    XCTAssertTrue([html containsString:@"Quoted text."], @"Surrounding content should still render");
    XCTAssertTrue([html containsString:@"Item one"], @"Surrounding content should still render");
}

- (void)testSetextHeadingNotTreatedAsHiddenRule
{
    int extFlags = 0;
    int rendFlags = HOEDOWN_HTML_HIDE_HORIZONTAL_RULES;

    NSString *markdown = @"Title\n---\n\nBody text.";
    NSString *html = [self renderMarkdown:markdown
                            withExtensions:extFlags
                             rendererFlags:rendFlags];

    XCTAssertTrue([html containsString:@"<h2"],
                  @"A setext heading underline is not a horizontal rule and must still render as <h2>");
    XCTAssertFalse([html containsString:@"<hr"], @"No actual rule was present in this input");
}

- (void)testMixedComplex
{
    // Complex document with multiple GFM features enabled
    int extFlags = HOEDOWN_EXT_TABLES |
                   HOEDOWN_EXT_FENCED_CODE |
                   HOEDOWN_EXT_AUTOLINK |
                   HOEDOWN_EXT_STRIKETHROUGH;
    int rendFlags = HOEDOWN_HTML_USE_TASK_LIST;

    [self verifyGoldenFile:@"mixed-complex"
            withExtensions:extFlags
             rendererFlags:rendFlags];
}

- (void)testEdgeCases
{
    // Test edge cases like empty input, special characters, etc.
    int extFlags = HOEDOWN_EXT_TABLES |
                   HOEDOWN_EXT_FENCED_CODE |
                   HOEDOWN_EXT_SPACE_HEADERS;
    int rendFlags = 0;

    [self verifyGoldenFile:@"edge-cases"
            withExtensions:extFlags
             rendererFlags:rendFlags];
}

#pragma mark - Regression Tests for Known Hoedown Limitations

/**
 * Regression test for Issue #34: Lists after colons
 *
 * NOTE: This issue is NOT currently fixed. Hoedown requires blank lines
 * before lists that follow paragraphs. This test documents the current
 * (non-ideal) behavior. Will be resolved by parser modernization (#77).
 *
 * Current behavior: Lists immediately following text with colons render
 * as paragraph text instead of proper <ul> or <ol> elements.
 *
 * Related: Issue #34, PR #70 (reverted)
 */
- (void)testRegressionIssue34_ListsAfterColons
{
    int extFlags = 0;
    int rendFlags = 0;

    // This currently produces broken output (lists don't render correctly)
    // The golden file documents the current behavior, not the desired behavior
    [self verifyGoldenFile:@"regression-issue34"
            withExtensions:extFlags
             rendererFlags:rendFlags];
}

/**
 * Regression test for Issue #36: Code blocks without blank lines
 *
 * FIXED: The markdown preprocessor now inserts blank lines before fenced
 * code blocks that immediately follow text, ensuring Hoedown recognizes
 * them correctly.
 *
 * Related: Issue #36
 */
- (void)testRegressionIssue36_CodeBlocksWithoutBlankLines
{
    int extFlags = HOEDOWN_EXT_FENCED_CODE;
    int rendFlags = 0;

    [self verifyGoldenFile:@"regression-issue36"
            withExtensions:extFlags
             rendererFlags:rendFlags];
}

/**
 * Regression test for Issue #37: Square brackets in code blocks
 *
 * FIXED: The markdown preprocessor inserts a zero-width space between
 * ] and : inside fenced code blocks, preventing Hoedown's is_ref() from
 * matching these patterns as reference links.
 *
 * Related: Issue #37
 */
- (void)testRegressionIssue37_SquareBracketsInCode
{
    int extFlags = HOEDOWN_EXT_FENCED_CODE;
    int rendFlags = HOEDOWN_HTML_BLOCKCODE_INFORMATION;

    [self verifyGoldenFile:@"regression-issue37"
            withExtensions:extFlags
             rendererFlags:rendFlags];
}

/**
 * Regression test for Issue #25: Adjacent shortcut links
 *
 * FIXED: The markdown preprocessor converts shortcut-style links [text]
 * to explicit form [text][] when followed by another [, preventing Hoedown
 * from misinterpreting the adjacent link syntax.
 *
 * Related: Issue #25
 */
- (void)testRegressionIssue25_AdjacentShortcutLinks
{
    int extFlags = 0;
    int rendFlags = 0;

    [self verifyGoldenFile:@"regression-issue25"
            withExtensions:extFlags
             rendererFlags:rendFlags];
}

/**
 * The Issue #25 workaround appends "[]" to bracketed text that is followed
 * by whitespace and "[". It applies only where a link reference is involved:
 * where neither that text nor the bracket after it is the label of a
 * reference definition, Hoedown would render the "[]" as text.
 */
- (void)testTaskItemStartingWithLinkHasNoEmptyBrackets
{
    NSString *html = [self renderMarkdown:
                          @"- [ ] [Open](https://example.com/1)\n"
                          @"- [x] [Done](https://example.com/2)\n"
                          @"- [-] [Partly](https://example.com/3)\n"
                          @"- [ ] [Reference][ref]\n"
                          @"\n"
                          @"[ref]: https://example.com/4\n"
                           withExtensions:0
                            rendererFlags:HOEDOWN_HTML_USE_TASK_LIST];

    XCTAssertFalse([html containsString:@"[]"],
                   @"No empty brackets should be rendered. Got: %@", html);
    XCTAssertTrue([html containsString:
                      @"data-checkbox-index=\"0\"> "
                      @"<a href=\"https://example.com/1\">Open</a>"],
                  @"Unchecked item: checkbox, then link. Got: %@", html);
    XCTAssertTrue([html containsString:
                      @"checked data-checkbox-index=\"1\"> "
                      @"<a href=\"https://example.com/2\">Done</a>"],
                  @"Checked item: checkbox, then link. Got: %@", html);
    XCTAssertTrue([html containsString:
                      @"data-checkbox-index=\"2\"> "
                      @"<a href=\"https://example.com/3\">Partly</a>"],
                  @"Indeterminate item: checkbox, then link. Got: %@", html);
    XCTAssertTrue([html containsString:
                      @"data-checkbox-index=\"3\"> "
                      @"<a href=\"https://example.com/4\">Reference</a>"],
                  @"Reference link item: checkbox, then link. Got: %@", html);
}

- (void)testTaskItemAfterUnclosedBracketHasNoEmptyBrackets
{
    NSString *html = [self renderMarkdown:
                          @"Range [0, 1) is half-open.\n"
                          @"\n"
                          @"- [ ] [Issue](https://example.com/1)\n"
                           withExtensions:0
                            rendererFlags:HOEDOWN_HTML_USE_TASK_LIST];

    XCTAssertFalse([html containsString:@"[]"],
                   @"No empty brackets should be rendered. Got: %@", html);
    XCTAssertTrue([html containsString:
                      @"data-checkbox-index=\"0\"> "
                      @"<a href=\"https://example.com/1\">Issue</a>"],
                  @"A bracket left open in an earlier paragraph should not "
                  @"matter. Got: %@", html);
}

- (void)testBracketedTextBeforeLinkHasNoEmptyBrackets
{
    NSString *html = [self renderMarkdown:
                          @"[WIP] [Fix the bug](https://example.com/1)\n"
                           withExtensions:0
                            rendererFlags:0];

    XCTAssertTrue([html containsString:
                      @"<p>[WIP] "
                      @"<a href=\"https://example.com/1\">Fix the bug</a></p>"],
                  @"Bracketed text before a link should stay as typed. "
                  @"Got: %@", html);
}

- (void)testBracketedTextBeforeBracketedTextHasNoEmptyBrackets
{
    NSString *html = [self renderMarkdown:@"See [1] [2] for details\n"
                           withExtensions:0
                            rendererFlags:0];

    XCTAssertTrue([html containsString:@"<p>See [1] [2] for details</p>"],
                  @"Bracketed text should stay as typed. Got: %@", html);
}

- (void)testCodeSpanBracketsHaveNoEmptyBrackets
{
    NSString *html = [self renderMarkdown:@"Use `a[0] [1]` here\n"
                           withExtensions:0
                            rendererFlags:0];

    XCTAssertTrue([html containsString:@"<code>a[0] [1]</code>"],
                  @"Code span should stay as typed. Got: %@", html);
}

- (void)testFootnoteReferencesHaveNoEmptyBrackets
{
    NSString *html = [self renderMarkdown:
                          @"One[^1] [^2]\n"
                          @"\n"
                          @"[^1]: first\n"
                          @"[^2]: second\n"
                           withExtensions:HOEDOWN_EXT_FOOTNOTES
                            rendererFlags:0];

    XCTAssertFalse([html containsString:@"[]"],
                   @"No empty brackets should be rendered. Got: %@", html);
    XCTAssertTrue([html containsString:@"id=\"fnref1\""]
                      && [html containsString:@"id=\"fnref2\""],
                  @"Both footnote references should render. Got: %@", html);
}

- (void)testBracketedTextBeforeFootnoteReferenceHasNoEmptyBrackets
{
    NSString *html = [self renderMarkdown:
                          @"Text [sic] [^1]\n"
                          @"\n"
                          @"[^1]: note\n"
                           withExtensions:HOEDOWN_EXT_FOOTNOTES
                            rendererFlags:0];

    XCTAssertFalse([html containsString:@"[]"],
                   @"No empty brackets should be rendered. Got: %@", html);
    XCTAssertTrue([html containsString:@"Text [sic] <sup id=\"fnref1\""],
                  @"Text and footnote reference should render. Got: %@",
                  html);
}

// The cases below render the same with and without the checks that leave
// text as typed; each one fails if a part of those checks is wrong.

- (void)testShortcutLinkLabelIsMatchedCaseInsensitively
{
    NSString *html = [self renderMarkdown:
                          @"[Foo] [bar] here\n"
                          @"\n"
                          @"[foo]: https://example.com/foo\n"
                           withExtensions:0
                            rendererFlags:0];

    XCTAssertTrue([html containsString:
                      @"<a href=\"https://example.com/foo\">Foo</a> "
                      @"[bar] here"],
                  @"A shortcut link before other brackets should render. "
                  @"Got: %@", html);
}

- (void)testBracketedTextIsNotPairedWithFollowingLabel
{
    NSString *html = [self renderMarkdown:
                          @"[x] [Bar] here\n"
                          @"\n"
                          @"[bar]: https://example.com/bar\n"
                           withExtensions:0
                            rendererFlags:0];

    XCTAssertTrue([html containsString:@"[x]"],
                  @"Bracketed text should stay text. Got: %@", html);
    XCTAssertFalse([html containsString:@">x</a>"],
                   @"Bracketed text should not become a link to the "
                   @"reference after it. Got: %@", html);
}

- (void)testAdjacentCaretLabelsAreShortcutLinksWithoutFootnotes
{
    NSString *html = [self renderMarkdown:
                          @"[^a] [^b]\n"
                          @"\n"
                          @"[^a]: https://example.com/a\n"
                          @"[^b]: https://example.com/b\n"
                           withExtensions:0
                            rendererFlags:0];

    XCTAssertTrue([html containsString:
                      @"<a href=\"https://example.com/a\">^a</a> "
                      @"<a href=\"https://example.com/b\">^b</a>"],
                  @"With footnotes off, \"[^a]\" is an ordinary link "
                  @"reference. Got: %@", html);
}

- (void)testShortcutLinkWrappedInBlockQuoteStillRenders
{
    NSString *html = [self renderMarkdown:
                          @"> Read the [user\n"
                          @"> guide] [sic] carefully.\n"
                          @"\n"
                          @"[user guide]: https://example.com/guide\n"
                           withExtensions:0
                            rendererFlags:0];

    XCTAssertTrue([html containsString:
                      @"<a href=\"https://example.com/guide\">user\nguide</a>"],
                  @"A label wrapped inside a block quote should still "
                  @"link. Got: %@", html);
}

- (void)testShortcutLinkInsideOpenBracketStillRenders
{
    NSString *html = [self renderMarkdown:
                          @"[x [y] [z] end\n"
                          @"\n"
                          @"[y]: https://example.com/y\n"
                           withExtensions:0
                            rendererFlags:0];

    XCTAssertTrue([html containsString:
                      @"<a href=\"https://example.com/y\">y</a>"],
                  @"A shortcut link after an open bracket should still "
                  @"link. Got: %@", html);
}

- (void)testShortcutLinkWithEscapedBracketInLabelStillRenders
{
    NSString *html = [self renderMarkdown:
                          @"\\][O \\[y] [z] end\n"
                          @"\n"
                          @"[O \\[y]: https://example.com/o\n"
                           withExtensions:0
                            rendererFlags:0];

    XCTAssertTrue([html containsString:
                      @"<a href=\"https://example.com/o\">O [y</a>"],
                  @"A label containing an escaped bracket should still "
                  @"link. Got: %@", html);
}

- (void)testShortcutLinkLabelWithTabStillRenders
{
    NSString *html = [self renderMarkdown:
                          @"[a\tb] [c] end\n"
                          @"\n"
                          @"[a  b]: https://example.com/ab\n"
                           withExtensions:0
                            rendererFlags:0];

    XCTAssertTrue([html containsString:@"href=\"https://example.com/ab\""],
                  @"A label whose tab Hoedown expands should still link. "
                  @"Got: %@", html);
}

- (void)testTaskItemsBeforeShortcutLinkKeepTheirCheckboxes
{
    NSString *html = [self renderMarkdown:
                          @"- [ ] [foo]\n"
                          @"- [ ] bar\n"
                          @"\n"
                          @"[foo]: https://example.com/foo\n"
                           withExtensions:0
                            rendererFlags:HOEDOWN_HTML_USE_TASK_LIST];

    XCTAssertTrue([html containsString:@"data-checkbox-index=\"0\""]
                      && [html containsString:@"data-checkbox-index=\"1\""],
                  @"Both items should keep their checkboxes. Got: %@", html);
}

#pragma mark - Edge Case Tests

/**
 * Test that nil input is handled gracefully without crashing.
 */
- (void)testNilInput
{
    int extFlags = 0;
    int rendFlags = 0;

    NSString *html = [self renderMarkdown:nil
                           withExtensions:extFlags
                            rendererFlags:rendFlags];

    // Should return empty string or nil, but not crash
    XCTAssertTrue(html == nil || [html length] == 0,
                  @"Nil input should produce empty output");
}

/**
 * Test that empty string input is handled correctly.
 */
- (void)testEmptyInput
{
    int extFlags = 0;
    int rendFlags = 0;

    NSString *html = [self renderMarkdown:@""
                           withExtensions:extFlags
                            rendererFlags:rendFlags];

    // Should return empty string, not crash
    XCTAssertNotNil(html, @"Empty input should produce non-nil output");
    XCTAssertTrue([html length] == 0,
                  @"Empty input should produce empty output");
}

/**
 * Test that whitespace-only input is handled correctly.
 */
- (void)testWhitespaceOnlyInput
{
    int extFlags = 0;
    int rendFlags = 0;

    NSString *html = [self renderMarkdown:@"   \n\n   \t\t\n"
                           withExtensions:extFlags
                            rendererFlags:rendFlags];

    XCTAssertNotNil(html, @"Whitespace input should produce non-nil output");
    // Whitespace may be preserved or collapsed, but should not crash
}

/**
 * Test comprehensive unicode support with golden file.
 */
- (void)testUnicodeComprehensive
{
    int extFlags = HOEDOWN_EXT_FENCED_CODE;
    int rendFlags = 0;

    [self verifyGoldenFile:@"unicode"
            withExtensions:extFlags
             rendererFlags:rendFlags];
}

/**
 * Test that malformed markdown doesn't crash the renderer.
 */
- (void)testMalformedMarkdown
{
    int extFlags = HOEDOWN_EXT_FENCED_CODE | HOEDOWN_EXT_TABLES;
    int rendFlags = 0;

    // Unclosed code block
    NSString *markdown1 = @"# Header\n```python\ncode without closing fence";
    NSString *html1 = [self renderMarkdown:markdown1
                            withExtensions:extFlags
                             rendererFlags:rendFlags];
    XCTAssertNotNil(html1, @"Unclosed code block should not crash");

    // Malformed table
    NSString *markdown2 = @"| Header |\n| No separator\n| Cell |";
    NSString *html2 = [self renderMarkdown:markdown2
                            withExtensions:extFlags
                             rendererFlags:rendFlags];
    XCTAssertNotNil(html2, @"Malformed table should not crash");

    // Unclosed emphasis
    NSString *markdown3 = @"**Bold without closing";
    NSString *html3 = [self renderMarkdown:markdown3
                            withExtensions:extFlags
                             rendererFlags:rendFlags];
    XCTAssertNotNil(html3, @"Unclosed emphasis should not crash");
}

/**
 * Test very large document performance.
 * This is a basic sanity check to ensure large inputs don't cause issues.
 */
- (void)testVeryLargeDocument
{
    int extFlags = HOEDOWN_EXT_FENCED_CODE | HOEDOWN_EXT_TABLES;
    int rendFlags = 0;

    // Generate a large markdown document (10,000 lines)
    NSMutableString *largeMarkdown = [NSMutableString string];
    for (int i = 0; i < 10000; i++) {
        [largeMarkdown appendFormat:@"Line %d with some text\n", i];
    }

    NSDate *start = [NSDate date];
    NSString *html = [self renderMarkdown:largeMarkdown
                           withExtensions:extFlags
                            rendererFlags:rendFlags];
    NSTimeInterval elapsed = -[start timeIntervalSinceNow];

    XCTAssertNotNil(html, @"Large document should render successfully");
    XCTAssertTrue(elapsed < 10.0,
                  @"Large document should render in reasonable time (<%f seconds)", elapsed);
}


#pragma mark - CRLF Line Ending Tests (Issue #382)

/**
 * Basic heading and paragraph with Windows CRLF line endings should render
 * identically to the same content with Unix LF endings.
 */
- (void)testHeadingAndParagraphWithCRLFLineEndings
{
    int extFlags = 0;
    int rendFlags = 0;

    NSString *lfMarkdown   = @"# Heading\n\nParagraph text.\n";
    NSString *crlfMarkdown = @"# Heading\r\n\r\nParagraph text.\r\n";

    NSString *lfHtml   = [self renderMarkdown:lfMarkdown
                               withExtensions:extFlags
                                rendererFlags:rendFlags];
    NSString *crlfHtml = [self renderMarkdown:crlfMarkdown
                               withExtensions:extFlags
                                rendererFlags:rendFlags];

    XCTAssertNotNil(crlfHtml, @"CRLF content should produce non-nil HTML");
    XCTAssertTrue([crlfHtml containsString:@"<h1 "],
                  @"CRLF heading should render as an <h1> element");
    XCTAssertTrue([crlfHtml containsString:@"Heading"],
                  @"CRLF heading text should appear in output");
    XCTAssertTrue([crlfHtml containsString:@"<p>"],
                  @"CRLF paragraph should render as <p>");
    XCTAssertEqualObjects(lfHtml, crlfHtml,
                          @"CRLF and LF content should produce identical HTML");
}

/**
 * MPPreprocessMarkdown Issue #254 workaround: list immediately after paragraph.
 * The regex that inserts a blank line uses \n, so it must also work with CRLF.
 */
- (void)testListAfterParagraphWithCRLFLineEndings
{
    int extFlags = 0;
    int rendFlags = 0;

    NSString *lfMarkdown   = @"Paragraph\n- List item\n";
    NSString *crlfMarkdown = @"Paragraph\r\n- List item\r\n";

    NSString *lfHtml   = [self renderMarkdown:lfMarkdown
                               withExtensions:extFlags
                                rendererFlags:rendFlags];
    NSString *crlfHtml = [self renderMarkdown:crlfMarkdown
                               withExtensions:extFlags
                                rendererFlags:rendFlags];

    XCTAssertTrue([crlfHtml containsString:@"<ul>"],
                  @"CRLF list after paragraph should render as <ul>");
    XCTAssertTrue([crlfHtml containsString:@"List item"],
                  @"CRLF list item text should appear in output");
    XCTAssertEqualObjects(lfHtml, crlfHtml,
                          @"CRLF and LF list-after-paragraph should produce identical HTML");
}

/**
 * MPPreprocessMarkdown Issue #36 workaround: fenced code block immediately after text.
 * The fence regex must also work when lines are terminated with CRLF.
 */
- (void)testFencedCodeAfterTextWithCRLFLineEndings
{
    int extFlags = HOEDOWN_EXT_FENCED_CODE;
    int rendFlags = 0;

    NSString *lfMarkdown   = @"Text\n```\ncode\n```\n";
    NSString *crlfMarkdown = @"Text\r\n```\r\ncode\r\n```\r\n";

    NSString *lfHtml   = [self renderMarkdown:lfMarkdown
                               withExtensions:extFlags
                                rendererFlags:rendFlags];
    NSString *crlfHtml = [self renderMarkdown:crlfMarkdown
                               withExtensions:extFlags
                                rendererFlags:rendFlags];

    XCTAssertTrue([crlfHtml containsString:@"<code"],
                  @"CRLF fenced code block should render as <code>");
    XCTAssertTrue([crlfHtml containsString:@"code"],
                  @"CRLF fenced code content should appear in output");
    XCTAssertEqualObjects(lfHtml, crlfHtml,
                          @"CRLF and LF fenced-code-after-text should produce identical HTML");
}


#pragma mark - Heading Anchor ID Tests

// Headings should always receive a text-derived id attribute so that
// CommonMark/GFM-style anchor links like [text](#section) navigate to
// the corresponding heading in the preview.

- (void)testHeadingHasSlugBasedAnchorId
{
    NSString *html = [self renderMarkdown:@"## Foo Bar"
                           withExtensions:0
                            rendererFlags:0];
    XCTAssertTrue([html containsString:@"id=\"foo-bar\""],
                  @"Heading should have a slug-based id derived from its text. Got: %@", html);
}

- (void)testHeadingAnchorIdPreservesUTF8
{
    NSString *html = [self renderMarkdown:@"## Introducción"
                           withExtensions:0
                            rendererFlags:0];
    XCTAssertTrue([html containsString:@"id=\"introducción\""],
                  @"Heading id should preserve UTF-8 multi-byte characters. Got: %@", html);
}

- (void)testHeadingAnchorIdStripsPunctuation
{
    NSString *html = [self renderMarkdown:@"# Hello, World!"
                           withExtensions:0
                            rendererFlags:0];
    XCTAssertTrue([html containsString:@"id=\"hello-world\""],
                  @"Heading id should drop ASCII punctuation. Got: %@", html);
}

- (void)testHeadingAnchorIdEmittedWithoutTOCPreference
{
    // Regression guard: ids must be emitted regardless of the
    // "Detect TOC token" preference state.
    self.delegate.renderTOC = NO;
    NSString *html = [self renderMarkdown:@"### Some Section"
                           withExtensions:0
                            rendererFlags:0];
    XCTAssertTrue([html containsString:@"id=\"some-section\""],
                  @"Heading id must be emitted independent of TOC preference. Got: %@", html);
}

// Rendered heading content always escapes special characters to HTML entities
// (&amp; / &lt; / &gt; ...), so the slug must skip &...; sequences the same way
// it already skips <...> tags. Otherwise literal letters leak into the id and
// anchor links like [text](#qa) silently fail to navigate.

- (void)testHeadingAnchorIdSkipsAmpEntity
{
    // "Q&A" renders as "Q&amp;A"; the slug must be "qa", not "qampa".
    NSString *html = [self renderMarkdown:@"## Q&A"
                           withExtensions:0
                            rendererFlags:0];
    XCTAssertTrue([html containsString:@"id=\"qa\""],
                  @"Heading id must skip the &amp; entity. Got: %@", html);
}

- (void)testHeadingAnchorIdSkipsLtGtEntity
{
    // "A < B" renders as "A &lt; B"; the entity is skipped like GitHub drops
    // the raw "<", but (matching GitHub's no-collapse behavior) the two
    // spaces surrounding it each become their own hyphen: "a--b", not "a-b"
    // or "a-lt-b".
    NSString *html = [self renderMarkdown:@"## A < B"
                           withExtensions:0
                            rendererFlags:0];
    XCTAssertTrue([html containsString:@"id=\"a--b\""],
                  @"Heading id must skip the &lt; entity. Got: %@", html);
}

- (void)testHeadingAnchorIdSkipsMultipleEntities
{
    // "Tips & Tricks" renders as "Tips &amp; Tricks"; the entity is skipped
    // like GitHub drops the raw "&", but (matching GitHub's no-collapse
    // behavior) the two spaces surrounding it each become their own hyphen:
    // "tips--tricks", not "tips-tricks" or "tips-amp-tricks".
    NSString *html = [self renderMarkdown:@"## Tips & Tricks"
                           withExtensions:0
                            rendererFlags:0];
    XCTAssertTrue([html containsString:@"id=\"tips--tricks\""],
                  @"Heading id must skip every HTML entity. Got: %@", html);
}

// Documents the current slug contract: identical headings are not uniquified,
// so "## C" and "## C++" both collapse to id="c". This pins the behavior so a
// future change to deduplication is a conscious decision, not a silent side
// effect.

- (void)testDuplicateHeadingsCollapseToSameId
{
    NSString *html = [self renderMarkdown:@"## C\n\n## C++\n"
                           withExtensions:0
                            rendererFlags:0];
    NSUInteger firstC = [html rangeOfString:@"id=\"c\""].location;
    NSUInteger secondC = [html rangeOfString:@"id=\"c\""
                                  options:0
                                    range:NSMakeRange(firstC + 1, html.length - firstC - 1)].location;
    XCTAssertNotEqual(firstC, NSNotFound, @"First heading should have id=\"c\". Got: %@", html);
    XCTAssertNotEqual(secondC, NSNotFound, @"Second heading should also have id=\"c\". Got: %@", html);
}

// Because this PR changes both the heading id and the TOC href, lock in the
// navigation guarantee: the TOC href must equal the heading id for the same
// heading text.

- (void)testTOCHrefMatchesHeadingId
{
    self.delegate.renderTOC = YES;
    NSString *html = [self renderMarkdown:@"[TOC]\n\n## Foo Bar"
                           withExtensions:0
                            rendererFlags:0];
    XCTAssertTrue([html containsString:@"href=\"#foo-bar\""],
                  @"TOC entry must link to the heading slug. Got: %@", html);
    XCTAssertTrue([html containsString:@"id=\"foo-bar\""],
                  @"Heading must carry the matching id. Got: %@", html);
}

// GitHub-slugger parity (github-slugger semantics). Unicode punctuation and
// symbols (em/en dashes, curly quotes, ellipsis, the Latin-1 ¡-¿ block, etc.)
// are dropped rather than passed through raw, Latin-1 uppercase letters are
// lowercased, and each space/tab maps to exactly one hyphen without
// collapsing runs. Context: #471.

- (void)testHeadingAnchorIdDropsEmDash
{
    NSString *html = [self renderMarkdown:@"## Pregunta 5 — Cobro de AWS Lambda"
                           withExtensions:0
                            rendererFlags:0];
    XCTAssertTrue([html containsString:@"id=\"pregunta-5--cobro-de-aws-lambda\""],
                  @"Em dash must be dropped, not passed through raw. Got: %@", html);
}

- (void)testHeadingAnchorIdLowercasesLatin1Uppercase
{
    NSString *html = [self renderMarkdown:@"## Índice"
                           withExtensions:0
                            rendererFlags:0];
    XCTAssertTrue([html containsString:@"id=\"índice\""],
                  @"Latin-1 uppercase letters must be lowercased. Got: %@", html);
}

- (void)testHeadingAnchorIdDropsInvertedQuestionMark
{
    NSString *html = [self renderMarkdown:@"## ¿Qué es AWS?"
                           withExtensions:0
                            rendererFlags:0];
    XCTAssertTrue([html containsString:@"id=\"qué-es-aws\""],
                  @"Inverted question mark and trailing '?' must be dropped. Got: %@", html);
}

- (void)testHeadingAnchorIdDropsEnDashBetweenWords
{
    NSString *html = [self renderMarkdown:@"## Conexión on-premises–AWS"
                           withExtensions:0
                            rendererFlags:0];
    XCTAssertTrue([html containsString:@"id=\"conexión-on-premisesaws\""],
                  @"En dash between words must be dropped with no hyphen left behind. Got: %@", html);
}

- (void)testHeadingAnchorIdDoesNotCollapseHyphenRuns
{
    NSString *html = [self renderMarkdown:@"## Foo --- Bar"
                           withExtensions:0
                            rendererFlags:0];
    XCTAssertTrue([html containsString:@"id=\"foo-----bar\""],
                  @"Consecutive spaces/hyphens must not collapse. Got: %@", html);
}

- (void)testHeadingAnchorIdKeepsUnchangedForOrdinaryUnicode
{
    NSString *html = [self renderMarkdown:@"## Introducción"
                           withExtensions:0
                            rendererFlags:0];
    XCTAssertTrue([html containsString:@"id=\"introducción\""],
                  @"Ordinary accented letters must pass through unchanged. Got: %@", html);
}

// Sanity check against a real-world heading (verbatim, not modified) from the
// AWS certification study notes that originally surfaced this mismatch with
// GitHub's slug algorithm.

- (void)testHeadingAnchorIdMatchesGitHubForRealWorldHeading
{
    NSString *html = [self renderMarkdown:@"### Pregunta 16 — Conexión privada y consistente on-premises–AWS"
                           withExtensions:0
                            rendererFlags:0];
    XCTAssertTrue([html containsString:@"id=\"pregunta-16--conexión-privada-y-consistente-on-premisesaws\""],
                  @"Heading id must match GitHub's slug for real-world content. Got: %@", html);
}

- (void)testHeadingAnchorIdFallsBackToSectionForPunctuationOnlyHeading
{
    NSString *html = [self renderMarkdown:@"## ¡¿?!"
                           withExtensions:0
                            rendererFlags:0];
    XCTAssertTrue([html containsString:@"id=\"section\""],
                  @"A punctuation-only heading must fall back to the 'section' id. Got: %@", html);
}

#pragma mark - GitHub-slugger Parity: UTF-8 Decoder Coverage (#503)

// These exercise decode_utf8_codepoint through the render path -- the newest
// and most intricate code in the slug algorithm. Ground truth for every parity
// assertion was captured by running github-slugger on the same input.
// Related to #503, #471.

// Valid 3-byte UTF-8 (CJK): decoded and, as ordinary letters, passed through
// unchanged -- github-slugger parity ("日本語" -> "日本語").
- (void)testHeadingAnchorIdPassesThroughThreeByteCJK
{
    NSString *html = [self renderMarkdown:@"## 日本語"
                           withExtensions:0
                            rendererFlags:0];
    XCTAssertTrue([html containsString:@"id=\"日本語\""],
                  @"Three-byte CJK codepoints must pass through unchanged. Got: %@", html);
}

// The U+00D7 (×) / U+00DE (Þ) boundary, symbol side: the multiplication sign is
// dropped while surrounding text stays -- "3×4 Grid" -> "34-grid".
- (void)testHeadingAnchorIdDropsMultiplicationSignAtBoundary
{
    NSString *html = [self renderMarkdown:@"## 3×4 Grid"
                           withExtensions:0
                            rendererFlags:0];
    XCTAssertTrue([html containsString:@"id=\"34-grid\""],
                  @"The U+00D7 multiplication sign must be dropped. Got: %@", html);
}

// The same boundary, letter side: Þ (U+00DE) and Ð (U+00D0) both lowercase to
// their two-byte forms -- "Þorn Ðeth" -> "þorn-ðeth".
- (void)testHeadingAnchorIdLowercasesLatin1BoundaryLetters
{
    NSString *html = [self renderMarkdown:@"## Þorn Ðeth"
                           withExtensions:0
                            rendererFlags:0];
    XCTAssertTrue([html containsString:@"id=\"þorn-ðeth\""],
                  @"Þ and Ð must lowercase to þ and ð. Got: %@", html);
}

// Back-to-back dropped codepoints (em dash, en dash, ellipsis) collapse to
// nothing, leaving no stray hyphens -- "Foo—–…Bar" -> "foobar".
- (void)testHeadingAnchorIdDropsConsecutivePunctuationCodepoints
{
    NSString *html = [self renderMarkdown:@"## Foo—–…Bar"
                           withExtensions:0
                            rendererFlags:0];
    XCTAssertTrue([html containsString:@"id=\"foobar\""],
                  @"Consecutive dropped punctuation must leave no hyphens. Got: %@", html);
}

// Valid 4-byte UTF-8 (emoji) is decoded and passed through raw. This is a
// documented scope boundary, NOT github-slugger parity: github-slugger drops
// emoji ("😀 Hi" -> "-hi"), but our algorithm only classifies the Latin-1 and
// General Punctuation ranges and passes every other codepoint through, so the
// emoji survives. The test pins today's behavior.
- (void)testHeadingAnchorIdPassesThroughFourByteEmoji
{
    NSString *html = [self renderMarkdown:@"## 😀 Hi"
                           withExtensions:0
                            rendererFlags:0];
    XCTAssertTrue([html containsString:@"id=\"😀-hi\""],
                  @"Four-byte emoji must be decoded and passed through raw. Got: %@", html);
}

#pragma mark - GitHub-slugger Parity: Leading Hyphen (#503)

// A heading that starts with dropped punctuation followed by a space yields a
// leading hyphen. Verified against github-slugger ("— Título" -> "-título"),
// so the leading hyphen is intentional GitHub parity, not a bug. Related to
// #503.
- (void)testHeadingAnchorIdKeepsLeadingHyphenFromDroppedPunctuation
{
    NSString *html = [self renderMarkdown:@"## — Título"
                           withExtensions:0
                            rendererFlags:0];
    XCTAssertTrue([html containsString:@"id=\"-título\""],
                  @"A leading dropped em dash + space must yield a leading hyphen. Got: %@", html);
}

#pragma mark - GitHub-slugger Parity: Scope Boundary (#503)

// Documented divergence: github-slugger lowercases every script via
// String.toLowerCase() ("Привет Мир" -> "привет-мир"), but our algorithm only
// lowercases the Latin-1 range and passes every other letter through raw, so
// Cyrillic keeps its original case. This pins today's behavior to make the
// scope boundary explicit for future readers. Related to #503, #471.
- (void)testHeadingAnchorIdDoesNotLowercaseCyrillic
{
    NSString *html = [self renderMarkdown:@"## Привет Мир"
                           withExtensions:0
                            rendererFlags:0];
    XCTAssertTrue([html containsString:@"id=\"Привет-Мир\""],
                  @"Cyrillic is passed through without lowercasing (scope boundary). Got: %@", html);
}

// Same scope boundary for Greek: github-slugger gives "καλημέρα-κόσμε"; we keep
// the original case.
- (void)testHeadingAnchorIdDoesNotLowercaseGreek
{
    NSString *html = [self renderMarkdown:@"## Καλημέρα Κόσμε"
                           withExtensions:0
                            rendererFlags:0];
    XCTAssertTrue([html containsString:@"id=\"Καλημέρα-Κόσμε\""],
                  @"Greek is passed through without lowercasing (scope boundary). Got: %@", html);
}

#pragma mark - Empty Heading Crash Regression (#479)

// A lone setext underline ('-' or '=') with no preceding text makes Hoedown
// emit a heading whose content is empty. The slug buffer must not be created
// with a zero unit, or Hoedown's hoedown_buffer_grow assertion aborts the
// whole app on the background render queue. These render through the real
// parse path, so before the fix they crash the test process outright.
// Related to #479.

- (void)testLoneHyphenHeadingDoesNotCrash
{
    NSString *html = [self renderMarkdown:@"-"
                           withExtensions:0
                            rendererFlags:0];
    XCTAssertTrue([html containsString:@"id=\"section\""],
                  @"Empty setext heading must render with the fallback id without "
                  @"crashing. Got: %@", html);
}

- (void)testLoneEqualsHeadingDoesNotCrash
{
    NSString *html = [self renderMarkdown:@"="
                           withExtensions:0
                            rendererFlags:0];
    XCTAssertTrue([html containsString:@"id=\"section\""],
                  @"Empty setext H1 heading must render with the fallback id "
                  @"without crashing. Got: %@", html);
}

- (void)testReportedHyphenCrashInputRenders
{
    // Exact document from the issue: it ends in a lone '-' after a blank line,
    // which Hoedown treats as an empty setext heading underline.
    NSString *html = [self renderMarkdown:@"_ - _ - _ -\n-\n\n-"
                           withExtensions:0
                            rendererFlags:0];
    XCTAssertNotNil(html,
                  @"Reported crash input must render to a non-nil string.");
    XCTAssertTrue([html containsString:@"id=\"section\""],
                  @"The trailing empty heading must render with the fallback id. "
                  @"Got: %@", html);
}

- (void)assertUnderlineActionWithExtensionEnabled:(BOOL)enabled
{
    MPDocument *document = [[MPDocument alloc] init];
    MPEditorView *editor = [[MPEditorView alloc] initWithFrame:NSMakeRect(0, 0, 400, 200)];
    document.editor = editor;
    BOOL previous = document.preferences.extensionUnderline;
    @try {
        document.preferences.extensionUnderline = enabled;
        editor.string = @"avant azerqzs après";
        editor.selectedRange = NSMakeRange(6, 7);
        [document toggleUnderline:nil];
        XCTAssertEqualObjects(editor.string, enabled
                              ? @"avant _azerqzs_ après"
                              : @"avant <u>azerqzs</u> après");
        XCTAssertEqualObjects([editor.string substringWithRange:editor.selectedRange], @"azerqzs");
        NSString *html = [self renderMarkdown:editor.string
                               withExtensions:enabled ? HOEDOWN_EXT_UNDERLINE : 0
                                rendererFlags:0];
        XCTAssertTrue([html containsString:@"<u>azerqzs</u>"], @"%@", html);
        XCTAssertFalse([html containsString:@"<em>azerqzs</em>"], @"%@", html);
        [document toggleUnderline:nil];
        XCTAssertEqualObjects(editor.string, @"avant azerqzs après");
        XCTAssertTrue(NSEqualRanges(editor.selectedRange, NSMakeRange(6, 7)));
    } @finally {
        document.preferences.extensionUnderline = previous;
        [document close];
    }
}

- (void)testUnderlineActionWithoutExtensionRendersUnderlineAndTogglesOff
{
    [self assertUnderlineActionWithExtensionEnabled:NO];
}

- (void)testUnderlineActionWithExtensionRendersUnderlineAndTogglesOff
{
    [self assertUnderlineActionWithExtensionEnabled:YES];
}

- (void)testAsterisksRemainItalicWithUnderlineExtension
{
    for (NSNumber *enabled in @[@NO, @YES]) {
        NSString *html = [self renderMarkdown:@"*azerqzs*"
                               withExtensions:enabled.boolValue ? HOEDOWN_EXT_UNDERLINE : 0
                                rendererFlags:0];
        XCTAssertTrue([html containsString:@"<em>azerqzs</em>"], @"%@", html);
    }
}

- (void)testEmptyHeadingWithTOCDoesNotCrash
{
    // The TOC header renderer has the same buffer-creation pattern and must
    // also survive empty heading content.
    self.delegate.renderTOC = YES;
    NSString *html = [self renderMarkdown:@"[TOC]\n\n-"
                           withExtensions:0
                            rendererFlags:0];
    XCTAssertNotNil(html,
                  @"Empty heading with TOC enabled must render without crashing.");
}

- (void)testPastingURLPreservesRenderedInlineMarkdown
{
    NSPasteboard *board = NSPasteboard.generalPasteboard;
    NSMutableArray *savedItems = [NSMutableArray array];
    for (NSPasteboardItem *item in board.pasteboardItems) {
        NSPasteboardItem *copy = [[NSPasteboardItem alloc] init];
        for (NSString *type in item.types) {
            NSData *data = [item dataForType:type];
            if (data) [copy setData:data forType:type];
        }
        [savedItems addObject:copy];
    }
    @try {
        [board clearContents];
        [board setString:@"https://example.com/a)" forType:NSPasteboardTypeString];
        NSArray *selections = @[@"![logo](logo.png)", @"my\\_var", @"`my\\_var`", @"**bold**"];
        for (NSString *selection in selections) {
            MPEditorView *view = [[MPEditorView alloc] initWithFrame:NSZeroRect];
            view.string = selection;
            view.selectedRange = NSMakeRange(0, selection.length);
            [view paste:nil];
            NSString *expected = [NSString stringWithFormat:@"[%@](https://example.com/a%%29)", selection];
            XCTAssertEqualObjects(view.string, expected);
            NSString *html = [self renderMarkdown:view.string withExtensions:0 rendererFlags:0];
            NSString *selectionHTML = [self renderMarkdown:selection withExtensions:0 rendererFlags:0];
            NSString *contents = [selectionHTML stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
            XCTAssertTrue([contents hasPrefix:@"<p>"] && [contents hasSuffix:@"</p>"]);
            contents = [contents substringWithRange:NSMakeRange(3, contents.length - 7)];
            NSString *expectedAnchor = [NSString stringWithFormat:@"<a href=\"https://example.com/a%%29\">%@</a>", contents];
            XCTAssertTrue([html containsString:expectedAnchor], @"%@ rendered as %@", selection, html);
        }
    } @finally {
        [board clearContents];
        if (savedItems.count) [board writeObjects:savedItems];
    }
}

#pragma mark - ATX Heading Requires a Space

/**
 * Render with the extension flags the app itself uses, so these tests fail if
 * the production flag builder stops requiring a space after the hashes.
 */
- (NSString *)renderWithProductionFlags:(NSString *)markdown
{
    int flags = [MPPreferences sharedInstance].extensionFlags;
    return [self renderMarkdown:markdown
                 withExtensions:flags
                  rendererFlags:0];
}

- (void)testProductionFlagsRequireSpaceInATXHeadings
{
    int flags = [MPPreferences sharedInstance].extensionFlags;
    XCTAssertTrue(flags & HOEDOWN_EXT_SPACE_HEADERS,
                  @"The app's extension flags must require a space after #");
}

- (void)testHashFollowedByTextIsNotAHeading
{
    NSString *html = [self renderWithProductionFlags:@"#198 fixed\n"];
    XCTAssertTrue([html containsString:@"<p>#198 fixed</p>"], @"%@", html);
    XCTAssertFalse([html containsString:@"<h1"], @"%@", html);
}

- (void)testWrappedLineStartingWithIssueNumberStaysInParagraph
{
    NSString *html =
        [self renderWithProductionFlags:@"Reported in\n#198 and fixed later\n"];
    NSString *expected = @"<p>Reported in\n#198 and fixed later</p>";
    XCTAssertTrue([html containsString:expected], @"%@", html);
    XCTAssertFalse([html containsString:@"<h1"], @"%@", html);
}

- (void)testIssueNumberInBlockquoteIsNotAHeading
{
    NSString *html = [self renderWithProductionFlags:@"> #198 fixed\n"];
    XCTAssertTrue([html containsString:@"<p>#198 fixed</p>"], @"%@", html);
    XCTAssertFalse([html containsString:@"<h1"], @"%@", html);
}

- (void)testATXHeadingsWithSpaceStillRender
{
    XCTAssertTrue([[self renderWithProductionFlags:@"# Title\n"]
                   containsString:@"<h1"]);
    XCTAssertTrue([[self renderWithProductionFlags:@"### Three\n"]
                   containsString:@"<h3"]);
    XCTAssertTrue([[self renderWithProductionFlags:@"# Title #\n"]
                   containsString:@"<h1"]);
}

- (void)testATXHeadingWithTabStillRenders
{
    // Hoedown expands tabs before checking for the space.
    NSString *html = [self renderWithProductionFlags:@"#\tTitle\n"];
    XCTAssertTrue([html containsString:@"<h1"], @"%@", html);
}

- (void)testRealHeadingAfterIssueNumberLineStillRenders
{
    NSString *html = [self renderWithProductionFlags:@"#198 notes\n\n# Real\n"];
    XCTAssertTrue([html containsString:@"<p>#198 notes</p>"], @"%@", html);
    XCTAssertTrue([html containsString:@"<h1"], @"%@", html);
}

- (void)testSevenHashesIsNotAHeading
{
    NSString *html = [self renderWithProductionFlags:@"####### seven\n"];
    XCTAssertTrue([html containsString:@"<p>####### seven</p>"], @"%@", html);
    XCTAssertFalse([html containsString:@"<h"], @"%@", html);
}

@end
