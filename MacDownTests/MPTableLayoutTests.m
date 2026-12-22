//
//  MPTableLayoutTests.m
//  MacDownTests
//
//  Preview table layout with GitHub2.css, export.css and table-resize.js in a
//  hosted legacy WebView 720px wide: undragged tables fit the pane and wrap,
//  dragged columns can narrow below their content, and an undragged table
//  carries no preview-only class or width.
//
//  Related to #682, #710, #711
//

#import <XCTest/XCTest.h>
#import <WebKit/WebKit.h>

static const CGFloat kMPTablePaneWidth = 720.0;

// Drives the preview's table-resize handles with synthetic mouse events and
// measures the result. Each scenario returns a JSON-serialisable object.
static NSString * const kMPTableHarness =
    @"window.__mdt = (function () {\n"
    @"  function fire(target, type, x) {\n"
    @"    target.dispatchEvent(new MouseEvent(type, {\n"
    @"      bubbles: true, cancelable: true, view: window,\n"
    @"      clientX: x, clientY: 10, button: 0, detail: type === 'dblclick' ? 2 : 1\n"
    @"    }));\n"
    @"  }\n"
    @"  function handle(table, column) {\n"
    @"    return table.querySelectorAll('.macdown-table-resize-handle')[column];\n"
    @"  }\n"
    @"  function handleX(table, column) {\n"
    @"    var r = handle(table, column).getBoundingClientRect();\n"
    @"    return r.left + r.width / 2;\n"
    @"  }\n"
    @"  function drag(table, column, dx) {\n"
    @"    var h = handle(table, column), x = handleX(table, column);\n"
    @"    fire(h, 'mousedown', x);\n"
    @"    fire(document, 'mousemove', x + dx / 2);\n"
    @"    fire(document, 'mousemove', x + dx);\n"
    @"    fire(document, 'mouseup', x + dx);\n"
    @"  }\n"
    @"  function click(table, column) {\n"
    @"    var h = handle(table, column), x = handleX(table, column);\n"
    @"    fire(h, 'mousedown', x);\n"
    @"    fire(document, 'mouseup', x);\n"
    @"  }\n"
    @"  function dblclick(table, column) {\n"
    @"    var h = handle(table, column), x = handleX(table, column);\n"
    @"    fire(h, 'mousedown', x);\n"
    @"    fire(document, 'mouseup', x);\n"
    @"    fire(h, 'mousedown', x);\n"
    @"    fire(document, 'mouseup', x);\n"
    @"    fire(h, 'dblclick', x);\n"
    @"  }\n"
    @"  // Counts the distinct line boxes occupied by the element's text.\n"
    @"  function lines(el) {\n"
    @"    var tops = {};\n"
    @"    var walker = document.createTreeWalker(el, NodeFilter.SHOW_TEXT, null, false);\n"
    @"    var node;\n"
    @"    while ((node = walker.nextNode())) {\n"
    @"      var range = document.createRange();\n"
    @"      range.selectNodeContents(node);\n"
    @"      var rects = range.getClientRects();\n"
    @"      for (var i = 0; i < rects.length; i++) {\n"
    @"        if (rects[i].width > 0) { tops[Math.round(rects[i].top)] = true; }\n"
    @"      }\n"
    @"    }\n"
    @"    return Object.keys(tops).length;\n"
    @"  }\n"
    @"  function cell(table, row, column) {\n"
    @"    return table.rows[row].cells[column];\n"
    @"  }\n"
    @"  function snapshot(table, row, column) {\n"
    @"    var c = cell(table, row, column);\n"
    @"    return {\n"
    @"      width: c.getBoundingClientRect().width,\n"
    @"      height: c.getBoundingClientRect().height,\n"
    @"      lines: lines(c)\n"
    @"    };\n"
    @"  }\n"
    @"  function state(table) {\n"
    @"    var cols = table.querySelectorAll('col');\n"
    @"    var colWidths = [];\n"
    @"    for (var i = 0; i < cols.length; i++) { colWidths.push(cols[i].style.width); }\n"
    @"    var classes = [];\n"
    @"    for (var j = 0; j < table.classList.length; j++) {\n"
    @"      if (table.classList[j].indexOf('macdown-') === 0) { classes.push(table.classList[j]); }\n"
    @"    }\n"
    @"    return {\n"
    @"      macdownClasses: classes.join(' '),\n"
    @"      inlineWidth: table.style.width,\n"
    @"      colWidths: colWidths.join(',')\n"
    @"    };\n"
    @"  }\n"
    @"  function geometry(table) {\n"
    @"    var de = document.documentElement;\n"
    @"    return {\n"
    @"      tableWidth: table.getBoundingClientRect().width,\n"
    @"      tableScrollWidth: table.scrollWidth,\n"
    @"      tableClientWidth: table.clientWidth,\n"
    @"      paneWidth: de.clientWidth,\n"
    @"      docScrollWidth: de.scrollWidth,\n"
    @"      parentIsBody: table.parentNode === document.body\n"
    @"    };\n"
    @"  }\n"
    @"  function t(i) { return document.querySelectorAll('table')[i]; }\n"
    @"\n"
    @"  return {\n"
    @"    // R1: prose table fits and its Notes cell wraps.\n"
    @"    proseFit: function () {\n"
    @"      var g = geometry(t(0));\n"
    @"      g.notesLines = lines(cell(t(0), 1, 1));\n"
    @"      return g;\n"
    @"    },\n"
    @"    // R1: unbreakable token scrolls inside the table.\n"
    @"    tokenScroll: function () { return geometry(t(0)); },\n"
    @"    // R2: drag column `column` by dx and report the measured cell (row, column).\n"
    @"    dragAndMeasure: function (column, dx, row) {\n"
    @"      var before = snapshot(t(0), row, column);\n"
    @"      drag(t(0), column, dx);\n"
    @"      return { before: before, after: snapshot(t(0), row, column) };\n"
    @"    },\n"
    @"    // R4: double-click reset after a narrowing drag.\n"
    @"    dragThenReset: function (column, dx) {\n"
    @"      var before = snapshot(t(0), 0, column);\n"
    @"      drag(t(0), column, dx);\n"
    @"      var dragged = snapshot(t(0), 0, column);\n"
    @"      dblclick(t(0), column);\n"
    @"      return { before: before, dragged: dragged,\n"
    @"               after: snapshot(t(0), 0, column), state: state(t(0)) };\n"
    @"    },\n"
    @"    // R4: a dragged width survives incremental re-render.\n"
    @"    dragThenRerender: function (column, dx, freshHTML) {\n"
    @"      drag(t(0), column, dx);\n"
    @"      var dragged = snapshot(t(0), 0, column);\n"
    @"      document.body.innerHTML = freshHTML;\n"
    @"      window.macdownInitTableResize();\n"
    @"      return { dragged: dragged, after: snapshot(t(0), 0, column),\n"
    @"               state: state(t(0)) };\n"
    @"    },\n"
    @"    // R5: undragged tables, and a motionless click, leave no preview state.\n"
    @"    untouchedState: function () {\n"
    @"      var initial = state(t(0));\n"
    @"      click(t(0), 0);\n"
    @"      return { initial: initial, afterClick: state(t(0)) };\n"
    @"    },\n"
    @"    // R6: a widened table scrolls at document level with no wrapper.\n"
    @"    widen: function (column, dx) {\n"
    @"      drag(t(0), column, dx);\n"
    @"      return geometry(t(0));\n"
    @"    },\n"
    @"    // #727: drag `column` and report another column's cell in `row`\n"
    @"    // (default: the header row).\n"
    @"    otherColumnAfterDrag: function (column, other, dx, row) {\n"
    @"      row = row || 0;\n"
    @"      var before = snapshot(t(0), row, other);\n"
    @"      drag(t(0), column, dx);\n"
    @"      return { before: before, after: snapshot(t(0), row, other) };\n"
    @"    },\n"
    @"    // #730: drag a column of t(0) and lay it out beside its undragged\n"
    @"    // twin t(1).\n"
    @"    dragBesideTwin: function (column, dx) {\n"
    @"      drag(t(0), column, dx);\n"
    @"      function layout(table) {\n"
    @"        var widths = [];\n"
    @"        for (var i = 0; i < table.rows[0].cells.length; i++) {\n"
    @"          widths.push(Math.round(cell(table, 0, i).getBoundingClientRect().width));\n"
    @"        }\n"
    @"        return { width: Math.round(table.getBoundingClientRect().width),\n"
    @"                 tableLayout: getComputedStyle(table).tableLayout,\n"
    @"                 cellWidths: widths.join(','),\n"
    @"                 macdownClasses: state(table).macdownClasses };\n"
    @"      }\n"
    @"      return { dragged: layout(t(0)), undragged: layout(t(1)) };\n"
    @"    }\n"
    @"  };\n"
    @"})();\n";

static BOOL MPTableSpinUntil(NSTimeInterval timeout, BOOL (^condition)(void))
{
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:timeout];
    while (!condition() && deadline.timeIntervalSinceNow > 0)
    {
        [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode
            beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
    }
    return condition();
}

static NSString *MPTableHTML(NSArray<NSString *> *headers,
                             NSArray<NSArray<NSString *> *> *rows)
{
    NSMutableString *html = [NSMutableString stringWithString:
        @"<table><thead><tr>"];
    for (NSString *header in headers)
        [html appendFormat:@"<th>%@</th>", header];
    [html appendString:@"</tr></thead><tbody>"];
    for (NSArray<NSString *> *row in rows)
    {
        [html appendString:@"<tr>"];
        for (NSString *value in row)
            [html appendFormat:@"<td>%@</td>", value];
        [html appendString:@"</tr>"];
    }
    [html appendString:@"</tbody></table>"];
    return html;
}

// The #682 reproduction: a long prose Notes cell.
static NSString *MPProseTable(void)
{
    return MPTableHTML(@[@"Name", @"Notes"],
        @[@[@"prose", @"This is a long sentence of ordinary prose that should "
                       "wrap inside the cell instead of pushing the table past "
                       "the edge of the preview pane."]]);
}

// A 300-character token with no break opportunity.
static NSString *MPTokenTable(void)
{
    NSString *token = [@"" stringByPaddingToLength:300 withString:@"a"
                                      startingAtIndex:0];
    return MPTableHTML(@[@"Key", @"Value"], @[@[@"token", token]]);
}

// A table whose natural width fits the pane; the widest text is a body cell.
static NSString *MPSmallTable(void)
{
    return MPTableHTML(@[@"Item", @"Description"],
        @[@[@"x", @"a short sentence with several words in it"]]);
}

// A table whose widest text is one word, so its column's narrowest auto
// width is the whole word (the #711 case).
static NSString *MPWordTable(void)
{
    return MPTableHTML(@[@"Key", @"Value"],
                       @[@[@"x", @"Supercalifragilisticexpialidocious"]]);
}

// A table whose widest text is a header label.
static NSString *MPHeaderTable(void)
{
    return MPTableHTML(@[@"Description of the setting", @"Value"],
                       @[@[@"a", @"b"]]);
}


@interface MPTableLayoutTests : XCTestCase
@property (nonatomic, strong) NSWindow *window;
@property (nonatomic, strong) WebView *webView;
@end


@implementation MPTableLayoutTests

- (void)setUp
{
    [super setUp];
    // A page that fails to load makes every measurement meaningless.
    self.continueAfterFailure = NO;
}

- (void)tearDown
{
    [self.window close];
    self.webView = nil;
    self.window = nil;
    [super tearDown];
}

// Loads the body with the preview's stylesheet order (theme, print.css,
// export.css last) and table-resize.js at the end of the body, as the
// preview template does, then installs the harness.
- (void)loadBody:(NSString *)body
{
    [self loadBody:body mediaStyle:nil];
}

// A media style takes effect only when set before the page loads.
- (void)loadBody:(NSString *)body mediaStyle:(NSString *)mediaStyle
{
    NSBundle *bundle = [NSBundle mainBundle];
    NSURL *themeURL = [bundle URLForResource:@"GitHub2" withExtension:@"css"
                                subdirectory:@"Styles"];
    NSURL *scriptURL = [bundle URLForResource:@"table-resize"
                                withExtension:@"js"
                                 subdirectory:@"Extensions"];
    XCTAssertNotNil(themeURL, @"The bundled GitHub2.css is missing");
    XCTAssertNotNil(scriptURL, @"The bundled table-resize.js is missing");

    self.window = [[NSWindow alloc]
        initWithContentRect:NSMakeRect(0, 0, kMPTablePaneWidth, 600)
                  styleMask:NSWindowStyleMaskBorderless
                    backing:NSBackingStoreBuffered defer:NO];
    self.window.releasedWhenClosed = NO;  // ARC owns the window.
    self.webView = [[WebView alloc]
        initWithFrame:NSMakeRect(0, 0, kMPTablePaneWidth, 600)];
    self.window.contentView = self.webView;
    self.webView.mediaStyle = mediaStyle;

    NSString *html = [NSString stringWithFormat:
        @"<!DOCTYPE html><html><head><meta charset=\"utf-8\">"
         "<link rel=\"stylesheet\" href=\"%@\">"
         "<link rel=\"stylesheet\" href=\"print.css\">"
         "<link rel=\"stylesheet\" href=\"export.css\">"
         "</head><body>%@<script src=\"table-resize.js\"></script>"
         "</body></html>", themeURL.absoluteString, body];
    [self.webView.mainFrame loadHTMLString:html
        baseURL:scriptURL.URLByDeletingLastPathComponent];

    WebView *webView = self.webView;
    BOOL loaded = MPTableSpinUntil(10.0, ^{
        return (BOOL)(!webView.isLoading && [[webView
            stringByEvaluatingJavaScriptFromString:
                @"String(document.readyState === 'complete' && "
                 "typeof window.macdownInitTableResize === 'function')"]
            isEqualToString:@"true"]);
    });
    XCTAssertTrue(loaded, @"The table page did not finish loading");
    // GitHub2 collapses table borders; export.css keeps header labels on
    // one line. Both being in effect shows the stylesheets loaded.
    NSString *styled = [self.webView stringByEvaluatingJavaScriptFromString:
        @"var th = document.querySelector('th');"
         "String(getComputedStyle(th.parentNode.parentNode.parentNode)"
         ".borderCollapse === 'collapse' && "
         "getComputedStyle(th).whiteSpace === 'nowrap')"];
    XCTAssertEqualObjects(styled, @"true",
                          @"GitHub2.css or export.css did not load");
    [self.webView stringByEvaluatingJavaScriptFromString:kMPTableHarness];
}

- (NSDictionary *)evaluate:(NSString *)expression
{
    NSString *script = [NSString stringWithFormat:@"JSON.stringify(%@)",
                        expression];
    NSString *json =
        [self.webView stringByEvaluatingJavaScriptFromString:script];
    NSDictionary *result = [NSJSONSerialization
        JSONObjectWithData:[json ?: @"" dataUsingEncoding:NSUTF8StringEncoding]
                   options:0 error:NULL];
    XCTAssertTrue([result isKindOfClass:[NSDictionary class]],
                  @"%@ returned %@", expression, json);
    return result;
}

static NSString *MPJSStringLiteral(NSString *value)
{
    NSData *data = [NSJSONSerialization dataWithJSONObject:@[value]
                                                   options:0 error:NULL];
    NSString *array = [[NSString alloc] initWithData:data
                                            encoding:NSUTF8StringEncoding];
    return [array substringWithRange:NSMakeRange(1, array.length - 2)];
}

static NSString *MPPreviewStateDescription(NSDictionary *state)
{
    return [NSString stringWithFormat:@"classes '%@', width '%@', cols '%@'",
            state[@"macdownClasses"], state[@"inlineWidth"],
            state[@"colWidths"]];
}

// An auto-state table: no macdown- class, no inline width, no col width.
- (void)assertNoPreviewState:(NSDictionary *)state context:(NSString *)context
{
    NSString *cols = [state[@"colWidths"]
        stringByReplacingOccurrencesOfString:@"," withString:@""];
    XCTAssertEqualObjects(state[@"macdownClasses"], @"",
                          @"%@: %@", context, MPPreviewStateDescription(state));
    XCTAssertEqualObjects(state[@"inlineWidth"], @"",
                          @"%@: %@", context, MPPreviewStateDescription(state));
    XCTAssertEqualObjects(cols, @"",
                          @"%@: %@", context, MPPreviewStateDescription(state));
}


#pragma mark - R1: undragged tables fit the pane

- (void)testProseTableFitsPaneAndWraps
{
    [self loadBody:MPProseTable()];
    NSDictionary *g = [self evaluate:@"__mdt.proseFit()"];
    XCTAssertLessThanOrEqual([g[@"tableWidth"] doubleValue],
                             [g[@"paneWidth"] doubleValue],
                             @"The prose table is wider than the pane: %@", g);
    XCTAssertLessThanOrEqual([g[@"paneWidth"] doubleValue], kMPTablePaneWidth);
    XCTAssertGreaterThan([g[@"notesLines"] integerValue], (NSInteger)1,
                         @"The Notes cell did not wrap: %@", g);
}

- (void)testUnbreakableTokenScrollsInsideTable
{
    [self loadBody:MPTokenTable()];
    NSDictionary *g = [self evaluate:@"__mdt.tokenScroll()"];
    XCTAssertLessThanOrEqual([g[@"tableWidth"] doubleValue],
                             [g[@"paneWidth"] doubleValue],
                             @"The token table is wider than the pane: %@", g);
    XCTAssertGreaterThan([g[@"tableScrollWidth"] doubleValue],
                         [g[@"tableClientWidth"] doubleValue] + 100.0,
                         @"The token does not scroll inside the table: %@", g);
}

- (void)testLongInlineCodeInTableCellWraps
{
    NSString *token = [@"" stringByPaddingToLength:300 withString:@"a"
                                      startingAtIndex:0];
    NSString *code = [NSString stringWithFormat:@"<code>%@</code>", token];
    NSString *body = MPTableHTML(@[@"Key", @"Value"],
                                 @[@[@"token", code]]);
    [self loadBody:body];
    NSDictionary *g = [self evaluate:@"__mdt.tokenScroll()"];
    XCTAssertLessThanOrEqual([g[@"tableWidth"] doubleValue],
                             [g[@"paneWidth"] doubleValue],
                             @"The inline-code table is wider than the pane: %@", g);
    XCTAssertLessThanOrEqual([g[@"tableScrollWidth"] doubleValue],
                             [g[@"tableClientWidth"] doubleValue] + 4.0,
                             @"Inline code did not wrap inside the table cell: %@", g);
}


#pragma mark - R2: dragged columns narrow below their content

- (void)testDraggedColumnNarrowsBelowBodyContentAndWraps
{
    [self loadBody:MPSmallTable()];
    NSDictionary *r = [self evaluate:@"__mdt.dragAndMeasure(1, -120, 1)"];
    NSDictionary *before = r[@"before"], *after = r[@"after"];
    XCTAssertEqual([before[@"lines"] integerValue], (NSInteger)1,
                   @"The fixture's body cell should start on one line: %@", r);
    XCTAssertLessThan([after[@"width"] doubleValue],
                      [before[@"width"] doubleValue] - 60.0,
                      @"The column did not narrow: %@", r);
    XCTAssertGreaterThan([after[@"lines"] integerValue],
                         [before[@"lines"] integerValue],
                         @"The narrowed body cell did not wrap: %@", r);
}

- (void)testDraggedColumnNarrowsBelowLongestWordAndWraps
{
    [self loadBody:MPWordTable()];
    NSDictionary *r = [self evaluate:@"__mdt.dragAndMeasure(1, -150, 1)"];
    NSDictionary *before = r[@"before"], *after = r[@"after"];
    XCTAssertEqual([before[@"lines"] integerValue], (NSInteger)1,
                   @"The fixture's word should start on one line: %@", r);
    XCTAssertLessThan([after[@"width"] doubleValue],
                      [before[@"width"] doubleValue] - 100.0,
                      @"The column did not narrow below its word: %@", r);
    XCTAssertGreaterThan([after[@"lines"] integerValue],
                         [before[@"lines"] integerValue],
                         @"The narrowed word did not wrap: %@", r);
}

- (void)testDraggedColumnNarrowsBelowHeaderLabelAndWraps
{
    [self loadBody:MPHeaderTable()];
    NSDictionary *r = [self evaluate:@"__mdt.dragAndMeasure(0, -100, 0)"];
    NSDictionary *before = r[@"before"], *after = r[@"after"];
    XCTAssertEqual([before[@"lines"] integerValue], (NSInteger)1,
                   @"The fixture's header should start on one line: %@", r);
    XCTAssertLessThan([after[@"width"] doubleValue],
                      [before[@"width"] doubleValue] - 50.0,
                      @"The header column did not narrow: %@", r);
    XCTAssertGreaterThan([after[@"lines"] integerValue],
                         [before[@"lines"] integerValue],
                         @"The narrowed header label did not wrap: %@", r);
}


#pragma mark - R4: widening, reset, re-render

- (void)testDraggedColumnWidens
{
    [self loadBody:MPSmallTable()];
    NSDictionary *r = [self evaluate:@"__mdt.dragAndMeasure(1, 150, 0)"];
    XCTAssertGreaterThan([r[@"after"][@"width"] doubleValue],
                         [r[@"before"][@"width"] doubleValue] + 100.0,
                         @"The column did not widen: %@", r);
}

- (void)testDoubleClickReturnsTableToAutoLayout
{
    [self loadBody:MPSmallTable()];
    NSDictionary *r = [self evaluate:@"__mdt.dragThenReset(1, -120)"];
    double natural = [r[@"before"][@"width"] doubleValue];
    XCTAssertLessThan([r[@"dragged"][@"width"] doubleValue], natural - 60.0,
                      @"The drag before the reset did not narrow: %@", r);
    XCTAssertEqualWithAccuracy([r[@"after"][@"width"] doubleValue], natural,
                               2.0, @"The column did not reset: %@", r);
    [self assertNoPreviewState:r[@"state"] context:@"After double-click"];
}

- (void)testDraggedWidthSurvivesIncrementalRerender
{
    [self loadBody:MPSmallTable()];
    double natural = [[self.webView stringByEvaluatingJavaScriptFromString:
        @"String(document.querySelectorAll('th')[1]"
         ".getBoundingClientRect().width)"] doubleValue];
    NSString *expression = [NSString stringWithFormat:
        @"__mdt.dragThenRerender(1, 150, %@)",
        MPJSStringLiteral(MPSmallTable())];
    NSDictionary *r = [self evaluate:expression];
    XCTAssertGreaterThan([r[@"dragged"][@"width"] doubleValue],
                         natural + 100.0,
                         @"The drag before the re-render did not widen: %@",
                         r);
    XCTAssertEqualWithAccuracy([r[@"after"][@"width"] doubleValue],
                               [r[@"dragged"][@"width"] doubleValue], 2.0,
                               @"The dragged width was lost on re-render: %@",
                               r);
}


// A re-render can land while the table is not laid out (inside a closed
// <details>, say), where cells measure 0 wide.
- (void)testRerenderWhileTableIsNotLaidOutKeepsUndraggedColumnWidths
{
    NSString *table = MPTableHTML(@[@"One", @"Two", @"Three"],
                                  @[@[@"a", @"b", @"c"]]);
    [self loadBody:table];
    NSString *expression = [NSString stringWithFormat:
        @"__mdt.dragThenRerender(0, 40, %@)",
        MPJSStringLiteral([NSString stringWithFormat:
            @"<div style=\"display:none\">%@</div>", table])];
    NSDictionary *r = [self evaluate:expression];
    NSArray<NSString *> *cols =
        [r[@"state"][@"colWidths"] componentsSeparatedByString:@","];
    XCTAssertEqual(cols.count, (NSUInteger)3, @"%@", r);
    for (NSUInteger i = 1; i < cols.count; i++)
        XCTAssertGreaterThanOrEqual(cols[i].doubleValue, 48.0,
            @"Column %lu collapsed after the re-render: %@",
            (unsigned long)i, r);
}


#pragma mark - R5: undragged tables carry no preview state

- (void)testUndraggedTableCarriesNoPreviewState
{
    [self loadBody:MPSmallTable()];
    NSDictionary *r = [self evaluate:@"__mdt.untouchedState()"];
    [self assertNoPreviewState:r[@"initial"] context:@"Undragged table"];
    [self assertNoPreviewState:r[@"afterClick"]
                       context:@"After a click with no drag"];
}


#pragma mark - R6: widened tables scroll the document

- (void)testWidenedTableScrollsDocumentWithoutWrapper
{
    [self loadBody:MPProseTable()];
    NSDictionary *g = [self evaluate:@"__mdt.widen(1, 900)"];
    XCTAssertGreaterThan([g[@"tableWidth"] doubleValue],
                         [g[@"paneWidth"] doubleValue],
                         @"The widened table did not exceed the pane: %@", g);
    XCTAssertGreaterThan([g[@"docScrollWidth"] doubleValue],
                         [g[@"paneWidth"] doubleValue],
                         @"The document does not scroll sideways: %@", g);
    XCTAssertEqualObjects(g[@"parentIsBody"], @YES,
                          @"The table was wrapped: %@", g);
}


#pragma mark - #727: a drag leaves other columns alone

- (void)testDragLeavesNarrowColumnAtAutoWidth
{
    [self loadBody:MPTableHTML(@[@"#", @"Name"], @[@[@"1", @"Alice"]])];
    NSDictionary *r = [self evaluate:@"__mdt.otherColumnAfterDrag(1, 0, 60)"];
    XCTAssertLessThan([r[@"before"][@"width"] doubleValue], 48.0,
                      @"The # column is not narrower than the minimum, so "
                       "this test cannot fail: %@", r);
    XCTAssertEqualWithAccuracy([r[@"after"][@"width"] doubleValue],
                               [r[@"before"][@"width"] doubleValue], 1.0,
                               @"Dragging Name changed the # column: %@", r);
}


#pragma mark - #729: columns beyond the header row stay visible

- (void)testDragKeepsColumnsBeyondHeaderRowVisible
{
    [self loadBody:MPTableHTML(@[@"Name", @"Role"],
        @[@[@"Alice", @"Engineer", @"Extra column text"]])];
    NSDictionary *r = [self evaluate:@"__mdt.otherColumnAfterDrag(0, 2, 40, 1)"];
    XCTAssertEqual([r[@"before"][@"lines"] integerValue], 1,
                   @"The extra cell starts wrapped, so this test cannot "
                    "fail: %@", r);
    XCTAssertGreaterThanOrEqual([r[@"after"][@"width"] doubleValue], 48.0,
                                @"The column beyond the header row collapsed "
                                 "after the drag: %@", r);
    XCTAssertEqual([r[@"after"][@"lines"] integerValue],
                   [r[@"before"][@"lines"] integerValue],
                   @"The extra cell's text wrapped after the drag: %@", r);
}


#pragma mark - #730: a dragged table prints like an undragged one

- (void)assertDraggedTablePrintsLikeUndragged:(NSString *)table
{
    [self loadBody:[table stringByAppendingString:table]
        mediaStyle:@"print"];
    NSDictionary *r = [self evaluate:@"__mdt.dragBesideTwin(1, 60)"];
    XCTAssertEqualObjects(r[@"dragged"][@"macdownClasses"],
                          @"macdown-table-sized",
                          @"The drag did not size the table: %@", r);
    XCTAssertEqualObjects(r[@"dragged"][@"width"], r[@"undragged"][@"width"],
                          @"%@", r);
    XCTAssertEqualObjects(r[@"dragged"][@"tableLayout"],
                          r[@"undragged"][@"tableLayout"], @"%@", r);
    XCTAssertEqualObjects(r[@"dragged"][@"cellWidths"],
                          r[@"undragged"][@"cellWidths"], @"%@", r);
}

- (void)testDraggedProseTablePrintsLikeUndragged
{
    [self assertDraggedTablePrintsLikeUndragged:MPProseTable()];
}

- (void)testDraggedCodeTablePrintsLikeUndragged
{
    [self assertDraggedTablePrintsLikeUndragged:
        MPTableHTML(@[@"#", @"Path"],
            @[@[@"1", @"<code>/usr/local/share/some/really/long/path/"
                       "without/break/opportunities/config.yaml</code>"]])];
}

@end
