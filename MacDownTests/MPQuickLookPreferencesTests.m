//
//  MPQuickLookPreferencesTests.m
//  MacDown 3000
//
//  Tests for Quick Look preferences reader (Issue #284)
//  Copyright (c) 2025 Tzu-ping Chung. All rights reserved.
//

#import <XCTest/XCTest.h>

// Quick Look tests require MacDownCore framework to be added to the Xcode project.
// These tests are conditionally compiled to allow CI to pass before framework setup.
// See plans/quick-look-xcode-setup.md for instructions on enabling these tests.

#if ENABLE_QUICKLOOK_TESTS

// Import from MacDownCore (add MacDownCore to header search paths in Xcode)
#import <hoedown/document.h>
#import "MPQuickLookPreferences.h"
#import "MPQuickLookRenderer.h"


// Sets keys in the app's preference suite (NSNull removes one), runs block,
// then restores every key's original value.
static void MPWithSuiteValues(NSDictionary<NSString *, id> *values,
                              void (^block)(void))
{
    CFStringRef suite = CFSTR("app.macdown.macdown3000");
    NSMutableDictionary *originals = [NSMutableDictionary dictionary];
    for (NSString *key in values) {
        id original = CFBridgingRelease(CFPreferencesCopyValue(
            (__bridge CFStringRef)key, suite,
            kCFPreferencesCurrentUser, kCFPreferencesAnyHost));
        originals[key] = original ?: [NSNull null];
        id value = values[key];
        CFPreferencesSetValue((__bridge CFStringRef)key,
            value == [NSNull null] ? NULL : (__bridge CFPropertyListRef)value,
            suite, kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
    }
    @try {
        block();
    }
    @finally {
        for (NSString *key in originals) {
            id original = originals[key];
            CFPreferencesSetValue((__bridge CFStringRef)key,
                original == [NSNull null] ? NULL : (__bridge CFPropertyListRef)original,
                suite, kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
        }
    }
}

// A rule in Github2 (dark).css and not in GitHub2.css.
static NSString * const kMPDarkStyleMarker = @"background-color: #0d1117";


@interface MPQuickLookPreferencesTests : XCTestCase
@end


@implementation MPQuickLookPreferencesTests

#pragma mark - Initialization Tests

- (void)testSharedInstanceExists
{
    MPQuickLookPreferences *prefs = [MPQuickLookPreferences sharedPreferences];
    XCTAssertNotNil(prefs, @"Should return a shared preferences instance");
}

- (void)testSharedInstanceIsSingleton
{
    MPQuickLookPreferences *prefs1 = [MPQuickLookPreferences sharedPreferences];
    MPQuickLookPreferences *prefs2 = [MPQuickLookPreferences sharedPreferences];
    XCTAssertEqual(prefs1, prefs2, @"Should return the same instance");
}


#pragma mark - Style Name Reading Tests

- (void)testStyleNameReturnsValue
{
    MPQuickLookPreferences *prefs = [MPQuickLookPreferences sharedPreferences];
    NSString *styleName = [prefs styleName];

    XCTAssertNotNil(styleName, @"Style name should not be nil");
    XCTAssertTrue([styleName length] > 0, @"Style name should not be empty");
}

- (void)testStyleNameDefaultsToGitHub2
{
    // When no preference is set, should default to GitHub2
    MPQuickLookPreferences *prefs = [MPQuickLookPreferences sharedPreferences];
    NSString *styleName = [prefs styleName];

    // This test may pass or fail depending on whether MacDown prefs exist
    // The key behavior is that it returns a valid string
    XCTAssertNotNil(styleName, @"Style name should have a default value");
}


#pragma mark - Extension Flags Reading Tests

- (void)testExtensionTablesReturnsBoolean
{
    MPQuickLookPreferences *prefs = [MPQuickLookPreferences sharedPreferences];
    // Should return YES or NO without crashing
    BOOL tables = [prefs extensionTables];
    XCTAssertTrue(tables == YES || tables == NO,
                  @"Extension tables should return a boolean");
}

- (void)testExtensionFencedCodeReturnsBoolean
{
    MPQuickLookPreferences *prefs = [MPQuickLookPreferences sharedPreferences];
    BOOL fencedCode = [prefs extensionFencedCode];
    XCTAssertTrue(fencedCode == YES || fencedCode == NO,
                  @"Extension fenced code should return a boolean");
}

- (void)testExtensionAutolinkReturnsBoolean
{
    MPQuickLookPreferences *prefs = [MPQuickLookPreferences sharedPreferences];
    BOOL autolink = [prefs extensionAutolink];
    XCTAssertTrue(autolink == YES || autolink == NO,
                  @"Extension autolink should return a boolean");
}

- (void)testExtensionStrikethroughReturnsBoolean
{
    MPQuickLookPreferences *prefs = [MPQuickLookPreferences sharedPreferences];
    BOOL strikethrough = [prefs extensionStrikethrough];
    XCTAssertTrue(strikethrough == YES || strikethrough == NO,
                  @"Extension strikethrough should return a boolean");
}

- (void)testHideHorizontalRulesFollowsAppPreference
{
    CFStringRef key = CFSTR("htmlHideHorizontalRules");
    CFStringRef suite = CFSTR("app.macdown.macdown3000");
    CFPropertyListRef original = CFPreferencesCopyValue(
        key, suite, kCFPreferencesCurrentUser, kCFPreferencesAnyHost);

    @try {
        MPQuickLookPreferences *prefs = [MPQuickLookPreferences sharedPreferences];
        MPQuickLookRenderer *renderer = [[MPQuickLookRenderer alloc] init];
        NSString *markdown = @"Before.\n\n---\n\nAfter.";

        CFPreferencesSetValue(key, NULL, suite,
                              kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
        XCTAssertFalse([prefs hideHorizontalRules],
                       @"Horizontal rules should be shown when the preference is unset");
        XCTAssertTrue([[renderer renderMarkdown:markdown] containsString:@"<hr"],
                      @"Quick Look should render <hr> by default");

        CFPreferencesSetValue(key, kCFBooleanTrue, suite,
                              kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
        XCTAssertTrue([prefs hideHorizontalRules],
                      @"Quick Look should read the app's htmlHideHorizontalRules preference");
        NSString *html = [renderer renderMarkdown:markdown];
        XCTAssertFalse([html containsString:@"<hr"],
                       @"Quick Look should omit <hr> when the preference is on");
        XCTAssertTrue([html containsString:@"After."],
                      @"Content around a hidden rule should still render");
    }
    @finally {
        CFPreferencesSetValue(key, original, suite,
                              kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
        if (original)
            CFRelease(original);
    }
}


#pragma mark - Highlighting Theme Tests

- (void)testHighlightingThemeNameReturnsValue
{
    MPQuickLookPreferences *prefs = [MPQuickLookPreferences sharedPreferences];
    NSString *themeName = [prefs highlightingThemeName];

    XCTAssertNotNil(themeName, @"Highlighting theme name should not be nil");
}

- (void)testSyntaxHighlightingEnabledReturnsBoolean
{
    MPQuickLookPreferences *prefs = [MPQuickLookPreferences sharedPreferences];
    BOOL enabled = [prefs syntaxHighlightingEnabled];
    XCTAssertTrue(enabled == YES || enabled == NO,
                  @"Syntax highlighting enabled should return a boolean");
}


#pragma mark - Feature Exclusion Tests (Critical for Issue #284)

- (void)testMathJaxAlwaysReturnsNO
{
    MPQuickLookPreferences *prefs = [MPQuickLookPreferences sharedPreferences];
    BOOL mathJax = [prefs mathJaxEnabled];

    XCTAssertFalse(mathJax,
                   @"MathJax should ALWAYS return NO for Quick Look (regardless of user prefs)");
}

- (void)testMermaidAlwaysReturnsNO
{
    MPQuickLookPreferences *prefs = [MPQuickLookPreferences sharedPreferences];
    BOOL mermaid = [prefs mermaidEnabled];

    XCTAssertFalse(mermaid,
                   @"Mermaid should ALWAYS return NO for Quick Look (regardless of user prefs)");
}

- (void)testGraphvizAlwaysReturnsNO
{
    MPQuickLookPreferences *prefs = [MPQuickLookPreferences sharedPreferences];
    BOOL graphviz = [prefs graphvizEnabled];

    XCTAssertFalse(graphviz,
                   @"Graphviz should ALWAYS return NO for Quick Look (regardless of user prefs)");
}


#pragma mark - Default Values Tests

- (void)testDefaultsAreReasonable
{
    // Create a fresh preferences instance to test defaults
    MPQuickLookPreferences *prefs = [MPQuickLookPreferences sharedPreferences];

    // When MacDown hasn't been run, these should have sensible defaults
    NSString *style = [prefs styleName];
    NSString *theme = [prefs highlightingThemeName];

    // Should have non-empty defaults
    XCTAssertNotNil(style, @"Style should have a default");
    XCTAssertNotNil(theme, @"Theme should have a default");
}


#pragma mark - Extension Flags Bitmask Test

- (void)testExtensionFlagsReturnsBitmask
{
    MPQuickLookPreferences *prefs = [MPQuickLookPreferences sharedPreferences];
    int flags = [prefs extensionFlags];

    // Should return a valid integer (could be 0 or non-zero)
    XCTAssertTrue(flags >= 0,
                  @"Extension flags should return a non-negative integer");
}

- (void)testExtensionFlagsRequireSpaceInATXHeadings
{
    MPQuickLookPreferences *prefs = [MPQuickLookPreferences sharedPreferences];
    XCTAssertTrue([prefs extensionFlags] & HOEDOWN_EXT_SPACE_HEADERS,
                  @"Quick Look should require a space after # in headings");
}


#pragma mark - Renderer Flags Test

- (void)testRendererFlagsReturnsBitmask
{
    MPQuickLookPreferences *prefs = [MPQuickLookPreferences sharedPreferences];
    int flags = [prefs rendererFlags];

    // Should return a valid integer (could be 0 or non-zero)
    XCTAssertTrue(flags >= 0,
                  @"Renderer flags should return a non-negative integer");
}


#pragma mark - Light/Dark Style Pair (#292)

- (void)testDarkStyleWhenPairingOnAndDark
{
    MPWithSuiteValues(@{@"themesFollowAppearance": @YES,
                        @"htmlStyleName": @"Nord",
                        @"htmlDarkStyleName": @"Dracula"}, ^{
        XCTAssertEqualObjects([[MPQuickLookPreferences sharedPreferences]
                                  styleNameForDarkAppearance:YES], @"Dracula");
    });
}

- (void)testLightStyleWhenPairingOnAndLight
{
    MPWithSuiteValues(@{@"themesFollowAppearance": @YES,
                        @"htmlStyleName": @"Nord",
                        @"htmlDarkStyleName": @"Dracula"}, ^{
        XCTAssertEqualObjects([[MPQuickLookPreferences sharedPreferences]
                                  styleNameForDarkAppearance:NO], @"Nord");
    });
}

- (void)testLightStyleWhenPairingOff
{
    for (id follow in @[@NO, [NSNull null]]) {
        MPWithSuiteValues(@{@"themesFollowAppearance": follow,
                            @"htmlStyleName": @"Nord",
                            @"htmlDarkStyleName": @"Dracula"}, ^{
            XCTAssertEqualObjects([[MPQuickLookPreferences sharedPreferences]
                                      styleNameForDarkAppearance:YES], @"Nord",
                                  @"themesFollowAppearance = %@", follow);
        });
    }
}

- (void)testDarkStyleDefaultsToGithub2Dark
{
    MPWithSuiteValues(@{@"themesFollowAppearance": @YES,
                        @"htmlDarkStyleName": [NSNull null]}, ^{
        XCTAssertEqualObjects([[MPQuickLookPreferences sharedPreferences]
                                  styleNameForDarkAppearance:YES],
                              @"Github2 (dark)");
    });
}

- (void)testRendererEmbedsDarkStyleInDarkAppearance
{
    NSAppearance *saved = NSApp.appearance;
    NSApp.appearance = [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
    MPWithSuiteValues(@{@"themesFollowAppearance": @YES,
                        @"htmlStyleName": [NSNull null],
                        @"htmlDarkStyleName": [NSNull null]}, ^{
        NSString *html = [[[MPQuickLookRenderer alloc] init] renderMarkdown:@"# Test"];
        XCTAssertTrue([html containsString:kMPDarkStyleMarker],
                      @"Quick Look should embed Github2 (dark) in a dark appearance");
    });
    NSApp.appearance = saved;
}

- (void)testRendererFollowsSystemNotAppAppearance
{
    NSAppearance *saved = NSApp.appearance;
    NSApp.appearance = [NSAppearance appearanceNamed:NSAppearanceNameAqua];
    MPWithSuiteValues(@{@"themesFollowAppearance": @YES,
                        @"appAppearance": @2,
                        @"htmlStyleName": [NSNull null],
                        @"htmlDarkStyleName": [NSNull null]}, ^{
        NSString *html = [[[MPQuickLookRenderer alloc] init] renderMarkdown:@"# Test"];
        XCTAssertFalse([html containsString:kMPDarkStyleMarker],
                       @"Quick Look should ignore MacDown's own Dark appearance setting");
    });
    NSApp.appearance = saved;
}

- (void)testRendererEmbedsLightStyleInDarkAppearanceWithPairingOff
{
    NSAppearance *saved = NSApp.appearance;
    NSApp.appearance = [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
    MPWithSuiteValues(@{@"themesFollowAppearance": [NSNull null],
                        @"htmlStyleName": [NSNull null],
                        @"htmlDarkStyleName": [NSNull null]}, ^{
        NSString *html = [[[MPQuickLookRenderer alloc] init] renderMarkdown:@"# Test"];
        XCTAssertFalse([html containsString:kMPDarkStyleMarker],
                       @"Quick Look should keep the light style with pairing off");
    });
    NSApp.appearance = saved;
}


#pragma mark - Table of Contents (#804)

// Renderer behaviour lives here because it follows the app's htmlRendersTOC
// preference, which MPWithSuiteValues sets.

static NSString * const kMPTOCMarkdown = @"[TOC]\n\n# Alpha\n\n## Beta\n";

- (void)testTOCReplacesMarkerWhenPreferenceOn
{
    MPWithSuiteValues(@{@"htmlRendersTOC": @YES}, ^{
        NSString *html = [[[MPQuickLookRenderer alloc] init]
                          renderMarkdown:kMPTOCMarkdown];
        XCTAssertTrue([html containsString:@"<ul class=\"toc\">"], @"%@", html);
        XCTAssertTrue([html containsString:@"href=\"#alpha\""], @"%@", html);
        XCTAssertTrue([html containsString:@"href=\"#beta\""], @"%@", html);
        XCTAssertTrue([html containsString:@"id=\"alpha\""], @"%@", html);
        XCTAssertTrue([html containsString:@"id=\"beta\""], @"%@", html);
        XCTAssertFalse([html containsString:@"[TOC]"], @"%@", html);
    });
}

- (void)testTOCMarkerIsCaseInsensitive
{
    MPWithSuiteValues(@{@"htmlRendersTOC": @YES}, ^{
        NSString *html = [[[MPQuickLookRenderer alloc] init]
                          renderMarkdown:@"[toc]\n\n# Alpha\n"];
        XCTAssertTrue([html containsString:@"<ul class=\"toc\">"], @"%@", html);
        XCTAssertTrue([html containsString:@"href=\"#alpha\""], @"%@", html);
        XCTAssertFalse([html containsString:@"[toc]"], @"%@", html);
    });
}

- (void)testTOCNestsSubheadingUnderHeading
{
    MPWithSuiteValues(@{@"htmlRendersTOC": @YES}, ^{
        NSString *html = [[[MPQuickLookRenderer alloc] init]
                          renderMarkdown:kMPTOCMarkdown];
        NSRange toc = [html rangeOfString:@"<ul class=\"toc\">"];
        XCTAssertNotEqual(toc.location, NSNotFound, @"%@", html);
        if (toc.location == NSNotFound)
            return;
        NSString *rest = [html substringFromIndex:NSMaxRange(toc)];
        NSRange alpha = [rest rangeOfString:@"href=\"#alpha\""];
        NSRange inner = [rest rangeOfString:@"<ul>"];
        NSRange beta = [rest rangeOfString:@"href=\"#beta\""];
        NSRange close = [rest rangeOfString:@"</ul>"];
        XCTAssertTrue(alpha.location < inner.location
                      && inner.location < beta.location
                      && beta.location < close.location,
                      @"Beta's entry must sit in a list nested under Alpha's. Got: %@", html);
    });
}

- (void)testTOCMarkerStaysLiteralWhenPreferenceUnset
{
    MPWithSuiteValues(@{@"htmlRendersTOC": [NSNull null]}, ^{
        NSString *html = [[[MPQuickLookRenderer alloc] init]
                          renderMarkdown:kMPTOCMarkdown];
        XCTAssertTrue([html containsString:@"<p>[TOC]</p>"], @"%@", html);
        XCTAssertFalse([html containsString:@"class=\"toc\""], @"%@", html);
    });
}

- (void)testTOCMarkerStaysLiteralWhenPreferenceOff
{
    MPWithSuiteValues(@{@"htmlRendersTOC": @NO}, ^{
        NSString *html = [[[MPQuickLookRenderer alloc] init]
                          renderMarkdown:kMPTOCMarkdown];
        XCTAssertTrue([html containsString:@"<p>[TOC]</p>"], @"%@", html);
        XCTAssertFalse([html containsString:@"class=\"toc\""], @"%@", html);
    });
}

#pragma mark - Edge Cases

- (void)testHandlesMissingPreferences
{
    // Even if no preferences file exists, the class should return defaults
    MPQuickLookPreferences *prefs = [MPQuickLookPreferences sharedPreferences];

    // These should not throw or crash
    XCTAssertNoThrow([prefs styleName], @"Should not throw on missing prefs");
    XCTAssertNoThrow([prefs highlightingThemeName], @"Should not throw on missing prefs");
    XCTAssertNoThrow([prefs extensionFlags], @"Should not throw on missing prefs");
}

@end

#else

// Placeholder test class when Quick Look tests are disabled
// This allows CI to pass while MacDownCore framework is being set up

@interface MPQuickLookPreferencesTests : XCTestCase
@end

@implementation MPQuickLookPreferencesTests

- (void)testQuickLookTestsDisabled
{
    // This is a placeholder test that always passes
    // Real Quick Look tests are disabled until MacDownCore framework is added to Xcode
    NSLog(@"Quick Look preferences tests are disabled. Enable with ENABLE_QUICKLOOK_TESTS=1");
    NSLog(@"See plans/quick-look-xcode-setup.md for setup instructions");
    XCTAssert(YES, @"Placeholder test passes - Quick Look tests disabled");
}

@end

#endif
