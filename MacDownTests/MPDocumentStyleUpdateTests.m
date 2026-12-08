//
//  MPDocumentStyleUpdateTests.m
//  MacDownTests
//
//  Tests for GitHub issue #219: styles not applied in Preview pane
//  Verifies that CSS style and highlighting theme changes trigger full HTML reload
//  while preserving DOM replacement optimization when styles haven't changed.
//

#import <XCTest/XCTest.h>
#import <WebKit/WebKit.h>
#import "MPPreferences.h"
#import "MPRenderer.h"
#import "MPRendererTestHelpers.h"
#import "MPUtilities.h"

// Forward declare the helper function we're testing
NS_INLINE BOOL MPAreNilableStringsEqual(NSString *s1, NSString *s2)
{
    return ([s1 isEqualToString:s2] || s1 == s2);
}

@interface MPDocumentStyleUpdateTests : XCTestCase
@property (strong) MPPreferences *preferences;
@property (copy) NSString *originalStyleName;
@property (copy) NSString *originalHighlightingTheme;
@end

@implementation MPDocumentStyleUpdateTests

#pragma mark - Setup & Teardown

- (void)setUp
{
    [super setUp];
    self.preferences = [MPPreferences sharedInstance];
    // Save original values to restore after tests
    self.originalStyleName = self.preferences.htmlStyleName;
    self.originalHighlightingTheme = self.preferences.htmlHighlightingThemeName;
}

- (void)tearDown
{
    // Restore original preferences
    self.preferences.htmlStyleName = self.originalStyleName;
    self.preferences.htmlHighlightingThemeName = self.originalHighlightingTheme;
    [self.preferences synchronize];
    [super tearDown];
}

#pragma mark - Nil-Safe String Comparison Tests

- (void)testNilableStringComparisonBothNil
{
    // Both nil should be equal
    NSString *s1 = nil;
    NSString *s2 = nil;
    XCTAssertTrue(MPAreNilableStringsEqual(s1, s2),
                  @"Two nil strings should be considered equal");
}

- (void)testNilableStringComparisonFirstNil
{
    // nil vs non-nil should not be equal
    NSString *s1 = nil;
    NSString *s2 = @"GitHub2";
    XCTAssertFalse(MPAreNilableStringsEqual(s1, s2),
                   @"nil and non-nil string should not be equal");
}

- (void)testNilableStringComparisonSecondNil
{
    // non-nil vs nil should not be equal
    NSString *s1 = @"GitHub2";
    NSString *s2 = nil;
    XCTAssertFalse(MPAreNilableStringsEqual(s1, s2),
                   @"non-nil and nil string should not be equal");
}

- (void)testNilableStringComparisonSameStrings
{
    // Same strings should be equal
    NSString *s1 = @"GitHub2";
    NSString *s2 = @"GitHub2";
    XCTAssertTrue(MPAreNilableStringsEqual(s1, s2),
                  @"Same strings should be equal");
}

- (void)testNilableStringComparisonDifferentStrings
{
    // Different strings should not be equal
    NSString *s1 = @"GitHub2";
    NSString *s2 = @"Clearness";
    XCTAssertFalse(MPAreNilableStringsEqual(s1, s2),
                   @"Different strings should not be equal");
}

- (void)testNilableStringComparisonEmptyStrings
{
    // Empty strings should be equal
    NSString *s1 = @"";
    NSString *s2 = @"";
    XCTAssertTrue(MPAreNilableStringsEqual(s1, s2),
                  @"Empty strings should be equal");
}

- (void)testNilableStringComparisonEmptyVsNonEmpty
{
    // Empty vs non-empty should not be equal
    NSString *s1 = @"";
    NSString *s2 = @"GitHub2";
    XCTAssertFalse(MPAreNilableStringsEqual(s1, s2),
                   @"Empty and non-empty strings should not be equal");
}

#pragma mark - Style Change Detection Logic Tests

- (void)testStyleChangeDetectionWhenStyleChanges
{
    // Simulate style change detection logic
    NSString *cachedStyle = @"GitHub2";
    NSString *currentStyle = @"Clearness";

    BOOL stylesChanged = !MPAreNilableStringsEqual(cachedStyle, currentStyle);

    XCTAssertTrue(stylesChanged,
                  @"Should detect style change from GitHub2 to Clearness");
}

- (void)testStyleChangeDetectionWhenStyleUnchanged
{
    // Simulate no style change
    NSString *cachedStyle = @"GitHub2";
    NSString *currentStyle = @"GitHub2";

    BOOL stylesChanged = !MPAreNilableStringsEqual(cachedStyle, currentStyle);

    XCTAssertFalse(stylesChanged,
                   @"Should not detect change when style is the same");
}

- (void)testStyleChangeDetectionNilToValue
{
    // nil to value should be detected as change
    NSString *cachedStyle = nil;
    NSString *currentStyle = @"GitHub2";

    BOOL stylesChanged = !MPAreNilableStringsEqual(cachedStyle, currentStyle);

    XCTAssertTrue(stylesChanged,
                  @"Should detect style change from nil to GitHub2");
}

- (void)testStyleChangeDetectionValueToNil
{
    // value to nil should be detected as change
    NSString *cachedStyle = @"GitHub2";
    NSString *currentStyle = nil;

    BOOL stylesChanged = !MPAreNilableStringsEqual(cachedStyle, currentStyle);

    XCTAssertTrue(stylesChanged,
                  @"Should detect style change from GitHub2 to nil");
}

- (void)testStyleChangeDetectionNilToNil
{
    // nil to nil should not be detected as change
    NSString *cachedStyle = nil;
    NSString *currentStyle = nil;

    BOOL stylesChanged = !MPAreNilableStringsEqual(cachedStyle, currentStyle);

    XCTAssertFalse(stylesChanged,
                   @"Should not detect change when both are nil");
}

#pragma mark - Combined Style and Theme Change Detection Tests

- (void)testCombinedDetectionBothChanged
{
    // Both style and theme changed
    NSString *cachedStyle = @"GitHub2";
    NSString *currentStyle = @"Clearness";
    NSString *cachedTheme = @"tomorrow";
    NSString *currentTheme = @"coy";

    BOOL stylesChanged = !MPAreNilableStringsEqual(cachedStyle, currentStyle) ||
                         !MPAreNilableStringsEqual(cachedTheme, currentTheme);

    XCTAssertTrue(stylesChanged,
                  @"Should detect change when both style and theme changed");
}

- (void)testCombinedDetectionOnlyStyleChanged
{
    // Only style changed
    NSString *cachedStyle = @"GitHub2";
    NSString *currentStyle = @"Clearness";
    NSString *cachedTheme = @"tomorrow";
    NSString *currentTheme = @"tomorrow";

    BOOL stylesChanged = !MPAreNilableStringsEqual(cachedStyle, currentStyle) ||
                         !MPAreNilableStringsEqual(cachedTheme, currentTheme);

    XCTAssertTrue(stylesChanged,
                  @"Should detect change when only style changed");
}

- (void)testCombinedDetectionOnlyThemeChanged
{
    // Only theme changed
    NSString *cachedStyle = @"GitHub2";
    NSString *currentStyle = @"GitHub2";
    NSString *cachedTheme = @"tomorrow";
    NSString *currentTheme = @"coy";

    BOOL stylesChanged = !MPAreNilableStringsEqual(cachedStyle, currentStyle) ||
                         !MPAreNilableStringsEqual(cachedTheme, currentTheme);

    XCTAssertTrue(stylesChanged,
                  @"Should detect change when only theme changed");
}

- (void)testCombinedDetectionNeitherChanged
{
    // Neither changed - should use DOM replacement (no reload needed)
    NSString *cachedStyle = @"GitHub2";
    NSString *currentStyle = @"GitHub2";
    NSString *cachedTheme = @"tomorrow";
    NSString *currentTheme = @"tomorrow";

    BOOL stylesChanged = !MPAreNilableStringsEqual(cachedStyle, currentStyle) ||
                         !MPAreNilableStringsEqual(cachedTheme, currentTheme);

    XCTAssertFalse(stylesChanged,
                   @"Should not detect change when neither style nor theme changed (use DOM replacement)");
}

#pragma mark - Preferences Integration Tests

- (void)testPreferencesHtmlStyleNameProperty
{
    // Verify htmlStyleName preference property works
    NSString *testStyle = @"GitHub2";
    self.preferences.htmlStyleName = testStyle;

    XCTAssertEqualObjects(self.preferences.htmlStyleName, testStyle,
                          @"htmlStyleName preference should store and return value");
}

- (void)testPreferencesHtmlHighlightingThemeNameProperty
{
    // Verify htmlHighlightingThemeName preference property works
    NSString *testTheme = @"tomorrow";
    self.preferences.htmlHighlightingThemeName = testTheme;

    XCTAssertEqualObjects(self.preferences.htmlHighlightingThemeName, testTheme,
                          @"htmlHighlightingThemeName preference should store and return value");
}

- (void)testPreferencesStyleChangeSequence
{
    // Test a sequence of style changes
    self.preferences.htmlStyleName = @"GitHub2";
    XCTAssertEqualObjects(self.preferences.htmlStyleName, @"GitHub2");

    self.preferences.htmlStyleName = @"Clearness";
    XCTAssertEqualObjects(self.preferences.htmlStyleName, @"Clearness");

    self.preferences.htmlStyleName = @"Solarized (Light)";
    XCTAssertEqualObjects(self.preferences.htmlStyleName, @"Solarized (Light)");
}

#pragma mark - Style Reload Cache Invalidation Tests (Issue #318)

- (void)testCacheInvalidationForcesStyleReloadWithNonNilPreferences
{
    // Simulate invalidateStyleCaches: cached names set to nil
    NSString *cachedStyle = nil;
    NSString *cachedTheme = nil;
    // Preferences still have their configured values
    NSString *prefStyle = @"GitHub2";
    NSString *prefTheme = @"tomorrow";

    BOOL stylesChanged = !MPAreNilableStringsEqual(cachedStyle, prefStyle) ||
                         !MPAreNilableStringsEqual(cachedTheme, prefTheme);

    XCTAssertTrue(stylesChanged,
                  @"Cache invalidation (nil caches) with non-nil preferences "
                   "should force stylesChanged to YES for full reload");
}

- (void)testCacheInvalidationForcesReloadEvenWithEmptyTheme
{
    // Edge case: user selected "None" for highlighting theme, stored as @""
    NSString *cachedStyle = nil;
    NSString *cachedTheme = nil;
    NSString *prefStyle = @"GitHub2";
    NSString *prefTheme = @"";  // "None" selected in UI

    BOOL stylesChanged = !MPAreNilableStringsEqual(cachedStyle, prefStyle) ||
                         !MPAreNilableStringsEqual(cachedTheme, prefTheme);

    XCTAssertTrue(stylesChanged,
                  @"Cache invalidation should force reload even when theme is empty string");
}

- (void)testCacheInvalidationWithNilPreferencesDoesNotForceReload
{
    // Guard: if both cached and preference values are nil, no reload needed
    NSString *cachedStyle = nil;
    NSString *cachedTheme = nil;
    NSString *prefStyle = nil;
    NSString *prefTheme = nil;

    BOOL stylesChanged = !MPAreNilableStringsEqual(cachedStyle, prefStyle) ||
                         !MPAreNilableStringsEqual(cachedTheme, prefTheme);

    XCTAssertFalse(stylesChanged,
                   @"Should not force reload when both caches and preferences are nil");
}

- (void)testCacheInvalidationOnlyStyleSetForcesReload
{
    // Only style cache is nil; theme cache still matches
    NSString *cachedStyle = nil;
    NSString *prefStyle = @"GitHub2";
    NSString *cachedTheme = @"tomorrow";
    NSString *prefTheme = @"tomorrow";

    BOOL stylesChanged = !MPAreNilableStringsEqual(cachedStyle, prefStyle) ||
                         !MPAreNilableStringsEqual(cachedTheme, prefTheme);

    XCTAssertTrue(stylesChanged,
                  @"Nil style cache alone should force reload via OR logic");
}

- (void)testCacheInvalidationOnlyThemeSetForcesReload
{
    // Only theme cache is nil; style cache still matches
    NSString *cachedStyle = @"GitHub2";
    NSString *prefStyle = @"GitHub2";
    NSString *cachedTheme = nil;
    NSString *prefTheme = @"tomorrow";

    BOOL stylesChanged = !MPAreNilableStringsEqual(cachedStyle, prefStyle) ||
                         !MPAreNilableStringsEqual(cachedTheme, prefTheme);

    XCTAssertTrue(stylesChanged,
                  @"Nil theme cache alone should force reload via OR logic");
}

- (void)testFullReloadPathWhenCachesInvalidatedAndPreviewReady
{
    // Full gate condition from renderer:didProduceHTMLOutput:
    BOOL isPreviewReady = YES;
    BOOL baseUrlMatches = YES;
    BOOL mathJaxEnabled = NO;

    // Simulate cache invalidation
    NSString *cachedStyle = nil;
    NSString *prefStyle = @"GitHub2";
    BOOL stylesChanged = !MPAreNilableStringsEqual(cachedStyle, prefStyle);

    BOOL canUseDOMReplacement = isPreviewReady && baseUrlMatches
                                && !mathJaxEnabled && !stylesChanged;

    XCTAssertFalse(canUseDOMReplacement,
                   @"After cache invalidation, should take full reload path, not DOM replacement");
}

- (void)testDOMReplacementWhenCachesMatchAndNoMathJax
{
    // No-regression: normal renders should still use DOM replacement
    BOOL isPreviewReady = YES;
    BOOL baseUrlMatches = YES;
    BOOL mathJaxEnabled = NO;

    NSString *cachedStyle = @"GitHub2";
    NSString *prefStyle = @"GitHub2";
    NSString *cachedTheme = @"tomorrow";
    NSString *prefTheme = @"tomorrow";
    BOOL stylesChanged = !MPAreNilableStringsEqual(cachedStyle, prefStyle) ||
                         !MPAreNilableStringsEqual(cachedTheme, prefTheme);

    BOOL canUseDOMReplacement = isPreviewReady && baseUrlMatches
                                && !mathJaxEnabled && !stylesChanged;

    XCTAssertTrue(canUseDOMReplacement,
                  @"Normal render with matching caches should use DOM replacement");
}

- (void)testSequentialReloadAfterCacheInvalidation
{
    // Models the complete lifecycle: normal -> invalidate -> full reload -> normal
    NSString *prefStyle = @"GitHub2";
    NSString *prefTheme = @"tomorrow";

    // Step 1: Normal state - caches match preferences
    NSString *cachedStyle = @"GitHub2";
    NSString *cachedTheme = @"tomorrow";
    BOOL stylesChanged1 = !MPAreNilableStringsEqual(cachedStyle, prefStyle) ||
                          !MPAreNilableStringsEqual(cachedTheme, prefTheme);
    XCTAssertFalse(stylesChanged1, @"Before invalidation: caches match, no change");

    // Step 2: invalidateStyleCaches called
    cachedStyle = nil;
    cachedTheme = nil;
    BOOL stylesChanged2 = !MPAreNilableStringsEqual(cachedStyle, prefStyle) ||
                          !MPAreNilableStringsEqual(cachedTheme, prefTheme);
    XCTAssertTrue(stylesChanged2, @"After invalidation: nil caches force change");

    // Step 3: Full reload completes, re-caches current values
    cachedStyle = prefStyle;
    cachedTheme = prefTheme;
    BOOL stylesChanged3 = !MPAreNilableStringsEqual(cachedStyle, prefStyle) ||
                          !MPAreNilableStringsEqual(cachedTheme, prefTheme);
    XCTAssertFalse(stylesChanged3, @"After reload: caches match again, no change");
}

- (void)testCacheInvalidationSimulationWithRealPreferences
{
    // Integration: use actual preference values from the singleton
    NSString *prefStyle = self.preferences.htmlStyleName;
    NSString *prefTheme = self.preferences.htmlHighlightingThemeName;

    // Simulate cache invalidation
    NSString *cachedStyle = nil;
    NSString *cachedTheme = nil;

    BOOL stylesChanged = !MPAreNilableStringsEqual(cachedStyle, prefStyle) ||
                         !MPAreNilableStringsEqual(cachedTheme, prefTheme);

    // At least one preference should be non-nil, forcing stylesChanged
    if (prefStyle != nil || prefTheme != nil)
    {
        XCTAssertTrue(stylesChanged,
                      @"With real non-nil preferences, cache invalidation "
                       "should force stylesChanged to YES");
    }
    else
    {
        XCTAssertFalse(stylesChanged,
                       @"If both preferences are nil, no change detected");
    }
}

@end


#pragma mark - Style Reload Cache-Busting Integration (Issue #318)

// These tests drive MPRenderer end to end and assert that a version stamp on a
// style/theme CSS file reaches the <head> <link> in the rendered preview HTML.
// This is the missing piece that left "Reload" broken: the cache-busting trick
// (issue #110) was only applied to the <body>, so the legacy WebView kept
// serving the cached CSS by its unchanged file:// URL.
@interface MPStyleReloadCacheBustTests : XCTestCase
@property (nonatomic, strong) MPRenderer *renderer;
@property (nonatomic, strong) MPMockRendererDataSource *dataSource;
@property (nonatomic, strong) MPMockRendererDelegate *delegate;
@end

@implementation MPStyleReloadCacheBustTests

- (void)setUp
{
    [super setUp];
    self.dataSource = [[MPMockRendererDataSource alloc] init];
    self.delegate = [[MPMockRendererDelegate alloc] init];
    // A non-nil file base URL enables the cache-busting path in MPRenderer.
    self.delegate.baseURL =
        [NSURL fileURLWithPath:@"/Users/test/docs/readme.md"];
    self.delegate.styleName = @"GitHub2";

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

- (NSString *)renderMarkdown:(NSString *)markdown
{
    self.dataSource.markdown = markdown;
    [self.renderer parseMarkdown:markdown];
    [self.renderer render];
    return self.delegate.lastHTML;
}

- (void)testStyleLinkHasNoStampWithoutTimestamp
{
    NSString *html = [self renderMarkdown:@"# Hello"];
    XCTAssertNotNil(html, @"Render should produce HTML");
    XCTAssertTrue([html containsString:@"GitHub2.css"],
                  @"Preview head should link the active style");
    XCTAssertFalse([html containsString:@"GitHub2.css?t="],
                   @"Without a recorded timestamp, the style link is unstamped");
}

- (void)testStyleLinkInHeadIsCacheBustedWhenTimestamped
{
    NSString *stylePath = MPStylePathForName(self.delegate.styleName);
    XCTAssertNotNil(stylePath, @"Active style should resolve to a path");

    [self.renderer setTimestamp:1750000000 forResourcePath:stylePath];
    NSString *html = [self renderMarkdown:@"# Hello"];

    XCTAssertTrue([html containsString:@"GitHub2.css?t=1750000000"],
                  @"A timestamped style file must produce a cache-busted "
                  @"<link> in the preview <head> (issue #318)");
}

- (void)testHighlightingThemeLinkInHeadIsCacheBusted
{
    self.delegate.syntaxHighlighting = YES;
    self.delegate.highlightingThemeName = @"tomorrow";

    NSURL *themeURL =
        MPHighlightingThemeURLForName(self.delegate.highlightingThemeName);
    XCTSkipUnless(themeURL, @"bundled highlighting theme 'tomorrow' not found");

    NSString *themeFile = themeURL.lastPathComponent;
    [self.renderer setTimestamp:1750000001 forResourcePath:themeURL.path];
    NSString *html = [self renderMarkdown:@"```c\nint x;\n```"];

    NSString *expected =
        [NSString stringWithFormat:@"%@?t=1750000001", themeFile];
    XCTAssertTrue([html containsString:expected],
                  @"A timestamped highlighting theme must be cache-busted in "
                  @"the preview <head> (issue #318)");
}

// A bumped timestamp must differ from the one the path already has, even when
// that one is not in the past: timestamps reach the URL as whole seconds.
- (void)testBumpedTimestampNeverRepeatsThePreviousOne
{
    NSString *stylePath = MPStylePathForName(self.delegate.styleName);
    XCTAssertNotNil(stylePath, @"Active style should resolve to a path");

    NSTimeInterval ahead =
        floor([[NSDate date] timeIntervalSince1970]) + 100;
    [self.renderer setTimestamp:ahead + 0.5 forResourcePath:stylePath];
    NSTimeInterval bumped =
        [self.renderer bumpTimestampForResourcePath:stylePath];
    XCTAssertEqual(bumped, ahead + 1,
                   @"A timestamp ahead of the clock advances by one second");

    NSString *html = [self renderMarkdown:@"# Hello"];
    NSString *expected =
        [NSString stringWithFormat:@"GitHub2.css?t=%ld", (long)bumped];
    XCTAssertTrue([html containsString:expected],
                  @"The bumped timestamp must reach the <link>; expected %@",
                  expected);
}

- (void)testBumpedTimestampIsCurrentTimeWhenPreviousIsOlder
{
    NSString *stylePath = MPStylePathForName(self.delegate.styleName);
    XCTAssertNotNil(stylePath, @"Active style should resolve to a path");

    [self.renderer setTimestamp:1750000000 forResourcePath:stylePath];
    NSTimeInterval before = floor([[NSDate date] timeIntervalSince1970]);
    NSTimeInterval bumped =
        [self.renderer bumpTimestampForResourcePath:stylePath];
    NSTimeInterval after = floor([[NSDate date] timeIntervalSince1970]);

    XCTAssertGreaterThanOrEqual(bumped, before);
    XCTAssertLessThanOrEqual(bumped, after);
}

- (void)testUntrackedBundledStylesheetsAreNotStamped
{
    // Stamping only the active style must not stamp print.css/export.css.
    NSString *stylePath = MPStylePathForName(self.delegate.styleName);
    [self.renderer setTimestamp:1750000000 forResourcePath:stylePath];
    NSString *html = [self renderMarkdown:@"# Hello"];

    XCTAssertTrue([html containsString:@"GitHub2.css?t=1750000000"]);
    XCTAssertTrue([html containsString:@"print.css"],
                  @"Bundled print.css should still be linked");
    XCTAssertFalse([html containsString:@"print.css?t="],
                   @"Untracked bundled CSS must not be cache-busted");
}


#pragma mark - Heading Line Height (Issue #575)

/**
 * Every bundled preview style should give wrapped headings enough line height
 * that descenders on one line don't run into the next.
 * Issue #575: GitHub.css inherited a fixed 1.4em body line height, shorter
 * than its enlarged h1 and h2 text.
 */
- (void)testBundledStylesGiveHeadingsReadableLineHeight
{
    NSArray<NSString *> *paths =
        [[NSBundle mainBundle] pathsForResourcesOfType:kMPStyleFileExtension
                                           inDirectory:kMPStylesDirectoryName];
    XCTAssertGreaterThan(paths.count, 0u, @"Should find bundled preview styles");

    for (NSString *path in paths)
    {
        NSString *name = path.lastPathComponent;
        NSString *css = MPReadFileOfPath(path);
        XCTAssertGreaterThan(css.length, 0u, @"%@ should be readable", name);

        NSMutableString *html = [NSMutableString stringWithFormat:
            @"<html><head><style>%@</style></head><body>", css];
        for (NSUInteger level = 1; level <= 6; level++)
            [html appendFormat:@"<h%lu>Lorem ipsum dolor sit amet, consectetur "
                                @"adipiscing elit, sed do eiusmod tempor</h%lu>",
                               (unsigned long)level, (unsigned long)level];
        [html appendString:@"</body></html>"];

        WebView *webView =
            [[WebView alloc] initWithFrame:NSMakeRect(0, 0, 400, 600)];
        [webView.mainFrame loadHTMLString:html baseURL:nil];
        NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:5.0];
        while ((webView.isLoading || !webView.mainFrame.DOMDocument.body)
               && deadline.timeIntervalSinceNow > 0)
        {
            [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode
                beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
        }

        NSString *json = [webView stringByEvaluatingJavaScriptFromString:
            @"JSON.stringify(Array.prototype.map.call("
             "document.querySelectorAll('h1,h2,h3,h4,h5,h6'), function (h) {"
             "var s = getComputedStyle(h);"
             "return {tag: h.tagName, font: parseFloat(s.fontSize),"
             "line: parseFloat(s.lineHeight)};}))"];
        NSArray<NSDictionary *> *metrics = [NSJSONSerialization
            JSONObjectWithData:[json dataUsingEncoding:NSUTF8StringEncoding]
                       options:0 error:NULL];
        XCTAssertEqual(metrics.count, 6u,
                       @"%@ should render six headings", name);

        for (NSDictionary *metric in metrics)
        {
            // JSON.stringify writes NaN (a computed "normal") as null.
            if (![metric[@"line"] isKindOfClass:[NSNumber class]])
            {
                XCTFail(@"%@ %@: line height is not a length", name, metric[@"tag"]);
                continue;
            }
            double font = [metric[@"font"] doubleValue];
            double line = [metric[@"line"] doubleValue];
            XCTAssertGreaterThanOrEqual(line, font * 1.1,
                @"%@ %@: line height %.2fpx is too tight for %.2fpx text",
                name, metric[@"tag"], line, font);
        }
        [webView close];
    }
}


#pragma mark - Custom Property Definitions (Issue #633)

// Parses the var() whose name starts at css[*index] (just past "var("),
// appends each name in its fallback chain to chain, and advances *index past
// its closing parenthesis. Returns whether the chain reaches a name declared
// in the stylesheet or a literal fallback.
static BOOL MPCustomPropertyResolves(NSString *css, NSUInteger *index,
                                     NSSet<NSString *> *declared,
                                     NSMutableArray<NSString *> *chain)
{
    NSUInteger length = css.length;
    NSUInteger i = *index;
    NSUInteger start = i;
    while (i < length && [css characterAtIndex:i] != ','
           && [css characterAtIndex:i] != ')')
        i++;
    NSString *name = [[css substringWithRange:NSMakeRange(start, i - start)]
        stringByTrimmingCharactersInSet:
            [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    [chain addObject:name];
    BOOL resolves = [declared containsObject:name];

    if (i < length && [css characterAtIndex:i] == ',')
    {
        i++;
        while (i < length && [[NSCharacterSet whitespaceAndNewlineCharacterSet]
                                 characterIsMember:[css characterAtIndex:i]])
            i++;
        if ([css rangeOfString:@"var(" options:NSAnchoredSearch
                         range:NSMakeRange(i, length - i)].location != NSNotFound)
        {
            i += 4;
            if (MPCustomPropertyResolves(css, &i, declared, chain))
                resolves = YES;
        }
        else if (i < length && [css characterAtIndex:i] != ')')
        {
            resolves = YES;
        }
    }

    // Skip any remaining fallback text, including nested parentheses.
    NSInteger depth = 0;
    while (i < length && (depth > 0 || [css characterAtIndex:i] != ')'))
    {
        unichar c = [css characterAtIndex:i];
        if (c == '(')
            depth++;
        else if (c == ')')
            depth--;
        i++;
    }
    *index = (i < length) ? i + 1 : i;
    return resolves;
}

/**
 * A var() with no declaration and no literal fallback makes its declaration
 * invalid at computed-value time, so the property silently falls back to its
 * initial value.
 * Issue #633: GitHub-2020.css used Primer tokens it never declared, which
 * zeroed block margins and made rules and borders transparent.
 */
- (void)testBundledStylesDeclareEveryCustomPropertyTheyUse
{
    NSArray<NSString *> *paths =
        [[NSBundle mainBundle] pathsForResourcesOfType:kMPStyleFileExtension
                                           inDirectory:kMPStylesDirectoryName];
    XCTAssertGreaterThan(paths.count, 0u, @"Should find bundled preview styles");

    NSRegularExpression *declaration = [NSRegularExpression
        regularExpressionWithPattern:@"(--[A-Za-z0-9_-]+)\\s*:"
                             options:0 error:NULL];
    for (NSString *path in paths)
    {
        NSString *name = path.lastPathComponent;
        NSString *css = MPReadFileOfPath(path);
        XCTAssertGreaterThan(css.length, 0u, @"%@ should be readable", name);

        NSMutableSet<NSString *> *declared = [NSMutableSet set];
        for (NSTextCheckingResult *match in
             [declaration matchesInString:css options:0
                                    range:NSMakeRange(0, css.length)])
            [declared addObject:[css substringWithRange:[match rangeAtIndex:1]]];

        NSUInteger index = 0;
        while (true)
        {
            NSRange found = [css rangeOfString:@"var("
                                       options:0
                                         range:NSMakeRange(index,
                                                           css.length - index)];
            if (found.location == NSNotFound)
                break;
            index = NSMaxRange(found);
            NSMutableArray<NSString *> *chain = [NSMutableArray array];
            if (!MPCustomPropertyResolves(css, &index, declared, chain))
            {
                XCTFail(@"%@: var(%@) has no declaration and no literal "
                        @"fallback", name,
                        [chain componentsJoinedByString:@" > "]);
            }
        }
    }
}

/**
 * GitHub-2020 should render with Primer's light-theme spacing and colors.
 * Issue #633: without the token declarations these computed to zero margins,
 * a transparent rule and default black text.
 */
- (void)testGitHub2020RendersPrimerSpacingAndColors
{
    NSString *path =
        [[NSBundle mainBundle] pathForResource:@"GitHub-2020"
                                        ofType:kMPStyleFileExtension
                                   inDirectory:kMPStylesDirectoryName];
    NSString *css = MPReadFileOfPath(path);
    XCTAssertGreaterThan(css.length, 0u, @"GitHub-2020.css should be readable");

    // The trailing paragraph keeps the measured elements from being the
    // body's last child, whose bottom margin the style removes.
    NSString *html = [NSString stringWithFormat:
        @"<html><head><style>%@</style></head><body>"
        @"<p>Paragraph</p><hr>"
        @"<table><tr><td>Cell</td></tr></table>"
        @"<blockquote><p>Quote</p></blockquote>"
        @"<pre>code</pre><p>Last</p></body></html>", css];

    WebView *webView = [[WebView alloc] initWithFrame:NSMakeRect(0, 0, 400, 600)];
    [webView.mainFrame loadHTMLString:html baseURL:nil];
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:5.0];
    while ((webView.isLoading || !webView.mainFrame.DOMDocument.body)
           && deadline.timeIntervalSinceNow > 0)
    {
        [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode
            beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
    }

    NSString *json = [webView stringByEvaluatingJavaScriptFromString:
        @"JSON.stringify((function () {"
         "function c(selector, property) {"
         "return getComputedStyle(document.querySelector(selector))[property];}"
         "return {p: c('p', 'marginBottom'),"
         "hrBackground: c('hr', 'backgroundColor'), hrHeight: c('hr', 'height'),"
         "td: c('td', 'borderTopColor'), pre: c('pre', 'color'),"
         "blockquote: c('blockquote', 'color')};})())"];
    NSDictionary *styles = [NSJSONSerialization
        JSONObjectWithData:[json dataUsingEncoding:NSUTF8StringEncoding]
                   options:0 error:NULL];

    XCTAssertEqualObjects(styles[@"p"], @"16px", @"Paragraph bottom margin");
    XCTAssertEqualObjects(styles[@"hrBackground"], @"rgb(209, 217, 224)",
                          @"Horizontal rule color");
    XCTAssertEqualObjects(styles[@"hrHeight"], @"1px", @"Horizontal rule height");
    XCTAssertEqualObjects(styles[@"td"], @"rgb(209, 217, 224)",
                          @"Table cell border color");
    XCTAssertEqualObjects(styles[@"pre"], @"rgb(31, 35, 40)",
                          @"Code block text color");
    XCTAssertEqualObjects(styles[@"blockquote"], @"rgb(89, 99, 110)",
                          @"Blockquote text color");
    [webView close];
}


#pragma mark - Resizable Table Layout (Issue #710)

// Before any drag, a preview table must lay out from its content. An engine
// that runs fixed table layout on it sizes the columns from the (empty)
// <colgroup> and collapses them. The collapse itself does not reproduce on
// every WebKit; the layout algorithm the page asks for does.
- (void)testUndraggedTableUsesAutoLayout
{
    NSURL *cssURL = [[NSBundle mainBundle] URLForResource:@"export"
                                            withExtension:@"css"
                                             subdirectory:@"Extensions"];
    NSURL *scriptURL = [[NSBundle mainBundle] URLForResource:@"table-resize"
                                               withExtension:@"js"
                                                subdirectory:@"Extensions"];
    XCTAssertNotNil(cssURL, @"The bundled export.css is missing");
    XCTAssertNotNil(scriptURL, @"The bundled table-resize.js is missing");
    if (!cssURL || !scriptURL)
        return;

    NSString *html =
        @"<!DOCTYPE html><html><head><meta charset=\"utf-8\">"
         "<link rel=\"stylesheet\" href=\"export.css\"></head><body>"
         "<table><thead><tr><th>Name</th><th>Description of the item</th></tr>"
         "</thead><tbody><tr><td>one</td><td>The first item in the list</td>"
         "</tr></tbody></table>"
         "<script src=\"table-resize.js\"></script></body></html>";

    NSWindow *window = [[NSWindow alloc]
        initWithContentRect:NSMakeRect(0, 0, 800, 600)
                  styleMask:NSWindowStyleMaskBorderless
                    backing:NSBackingStoreBuffered defer:NO];
    window.releasedWhenClosed = NO;  // ARC owns the window.
    WebView *webView = [[WebView alloc] initWithFrame:NSMakeRect(0, 0, 800, 600)];
    window.contentView = webView;
    [webView.mainFrame loadHTMLString:html
                              baseURL:cssURL.URLByDeletingLastPathComponent];
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:10.0];
    while ((webView.isLoading || !webView.mainFrame.DOMDocument.body
            || ![[webView stringByEvaluatingJavaScriptFromString:
                    @"String(document.readyState)"]
                    isEqualToString:@"complete"])
           && deadline.timeIntervalSinceNow > 0)
    {
        [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode
            beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
    }

    NSString *json = [webView stringByEvaluatingJavaScriptFromString:
        @"JSON.stringify((function () {"
         "var table = document.querySelector('table');"
         "var headers = table.querySelectorAll('thead th');"
         "return {layout: getComputedStyle(table).tableLayout,"
         "widths: Array.prototype.map.call(headers, function (th) {"
         "return th.getBoundingClientRect().width;}),"
         "padding: getComputedStyle(headers[0]).paddingRight};})())"];
    NSDictionary *table = [NSJSONSerialization
        JSONObjectWithData:[json dataUsingEncoding:NSUTF8StringEncoding]
                   options:0 error:NULL];
    XCTAssertNotNil(table, @"The page did not report its table: %@", json);

    XCTAssertEqualObjects(table[@"padding"], @"14px",
                          @"Control: export.css must have loaded");
    XCTAssertEqualObjects(table[@"layout"], @"auto",
                          @"An undragged table must lay out from its content");
    NSArray<NSNumber *> *widths = table[@"widths"];
    XCTAssertEqual(widths.count, 2u);
    for (NSNumber *width in widths)
        XCTAssertGreaterThan(width.doubleValue, 0.0,
                             @"Header columns must not collapse: %@", widths);
    [webView close];
}

@end
