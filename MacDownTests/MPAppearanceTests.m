//
//  MPAppearanceTests.m
//  MacDownTests
//
//  App appearance (#576) and paired light/dark themes (#292, PR #426).
//

#import <XCTest/XCTest.h>
#import <Cocoa/Cocoa.h>
#import "MPDocument.h"
#import "MPDocumentWindowTestSupport.h"
#import "MPGeneralPreferencesViewController.h"
#import "MPPreferences.h"
#import "MPRenderer.h"
#import "MPUtilities.h"

@interface MPPreferences (AppearanceTesting)
- (instancetype)initWithDefaults:(NSUserDefaults *)defaults domain:(NSString *)domain
                    legacyReader:(NSDictionary *(^)(void))reader;
@end

@interface MPDocument (AppearanceTesting)
@property (readonly) MPRenderer *renderer;
@end

@interface MPRenderer (AppearanceTesting)
@property (copy) NSString *styleName;
@end


static NSString * const kLightEditor = @"Mou Paper+";
static NSString * const kDarkEditor = @"Mou Night+";
static NSString * const kLightStyle = @"GitHub2";
static NSString * const kDarkStyle = @"Github2 (dark)";

static NSAppearance *MPAqua(void)
{
    return [NSAppearance appearanceNamed:NSAppearanceNameAqua];
}

static NSAppearance *MPDarkAqua(void)
{
    return [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
}

static BOOL MPIsDark(NSAppearance *appearance)
{
    return [[appearance bestMatchFromAppearancesWithNames:
        @[NSAppearanceNameAqua, NSAppearanceNameDarkAqua]]
        isEqualToString:NSAppearanceNameDarkAqua];
}

static CGFloat MPBrightness(NSColor *color)
{
    return [color colorUsingColorSpace:[NSColorSpace sRGBColorSpace]]
        .brightnessComponent;
}

/// Reads a preference that may not exist yet, failing instead of throwing.
static id MPGet(MPPreferences *preferences, NSString *key)
{
    if (![preferences respondsToSelector:NSSelectorFromString(key)])
    {
        XCTFail(@"MPPreferences has no %@", key);
        return nil;
    }
    return [preferences valueForKey:key];
}

static void MPSet(MPPreferences *preferences, NSString *key, id value)
{
    NSString *setter = [NSString stringWithFormat:@"set%@%@:",
        [[key substringToIndex:1] uppercaseString], [key substringFromIndex:1]];
    if (![preferences respondsToSelector:NSSelectorFromString(setter)])
    {
        XCTFail(@"MPPreferences has no %@", setter);
        return;
    }
    [preferences setValue:value forKey:key];
}


@interface MPAppearanceTests : XCTestCase
@property (strong) NSAppearance *savedAppAppearance;
@property (copy) NSDictionary *savedArgumentDomain;
@property (strong) MPDocument *document;
@property (strong) NSString *suiteName;
@property (strong) NSUserDefaults *suite;
@end


@implementation MPAppearanceTests

- (void)setUp
{
    [super setUp];
    self.savedAppAppearance = NSApp.appearance;
    NSApp.appearance = MPAqua();
    self.savedArgumentDomain = [[NSUserDefaults standardUserDefaults]
        volatileDomainForName:NSArgumentDomain];
}

- (void)tearDown
{
    [self.document close];
    self.document = nil;
    if (self.suiteName)
        [self.suite removePersistentDomainForName:self.suiteName];
    [[NSUserDefaults standardUserDefaults]
        setVolatileDomain:self.savedArgumentDomain ?: @{}
                  forName:NSArgumentDomain];
    NSApp.appearance = self.savedAppAppearance;
    [super tearDown];
}

#pragma mark - Helpers

/// Preferences backed by a throwaway defaults suite; loading, including the
/// migrations, has finished when this returns.
- (MPPreferences *)isolatedPreferences
{
    self.suiteName = [@"appearance.test."
        stringByAppendingString:NSUUID.UUID.UUIDString];
    self.suite = [[NSUserDefaults alloc] initWithSuiteName:self.suiteName];
    [self.suite setBool:YES forKey:@"MPDidMigrateFromLegacyBundleIdentifier"];
    return [[MPPreferences alloc] initWithDefaults:self.suite
                                            domain:self.suiteName
                                      legacyReader:^NSDictionary *{ return nil; }];
}

/// Values the shared preferences (read by documents and panes) see, without
/// writing the real defaults domain.
- (void)overlayDefaults:(NSDictionary *)values
{
    NSMutableDictionary *merged =
        [self.savedArgumentDomain mutableCopy] ?: [NSMutableDictionary dictionary];
    [merged addEntriesFromDictionary:values];
    [[NSUserDefaults standardUserDefaults]
        setVolatileDomain:merged forName:NSArgumentDomain];
}

- (void)overlayPairedThemes
{
    [self overlayDefaults:@{
        @"themesFollowAppearance": @YES,
        @"editorStyleName": kLightEditor,
        @"editorDarkStyleName": kDarkEditor,
        @"htmlStyleName": kLightStyle,
        @"htmlDarkStyleName": kDarkStyle,
    }];
}

- (MPDocument *)loadedDocument
{
    self.document = [[MPDocument alloc] init];
    XCTAssertNotNil(MPLoadDocumentWindow(self.document));
    // The document sets up its editor in a block it queues on the main queue.
    MPDocument *document = self.document;
    XCTAssertTrue(MPRunLoopUntil(5, ^BOOL{
        return [[[document valueForKey:@"highlighter"] valueForKey:@"isActive"] boolValue];
    }), @"the editor must finish setting up");
    [self.document.renderer render];
    return self.document;
}

- (NSColor *)editorBackgroundOfDocument:(MPDocument *)document
{
    NSTextView *editor = [document valueForKey:@"editor"];
    return editor.backgroundColor;
}

/// The appearance popup, found by its binding: the item titles are localized
/// ("Systemeinstellung", "Hell", "Dunkel" on a German Mac).
- (NSPopUpButton *)appearancePopupIn:(NSView *)view
{
    if ([view isKindOfClass:[NSPopUpButton class]])
    {
        NSPopUpButton *popup = (NSPopUpButton *)view;
        NSDictionary *binding = [popup infoForBinding:NSSelectedTagBinding];
        if ([binding[NSObservedKeyPathKey]
                isEqualToString:@"self.preferences.appAppearance"])
            return popup;
    }
    for (NSView *sub in view.subviews)
    {
        NSPopUpButton *found = [self appearancePopupIn:sub];
        if (found)
            return found;
    }
    return nil;
}

#pragma mark - C1: app appearance

// AC1a
- (void)testGeneralPaneHasBoundAppearancePopupDefaultingToSystem
{
    MPGeneralPreferencesViewController *pane =
        [[MPGeneralPreferencesViewController alloc] init];
    NSPopUpButton *popup = [self appearancePopupIn:pane.view];
    XCTAssertNotNil(popup, @"the General pane needs a System/Light/Dark popup");
    NSArray *tags = [popup.itemArray valueForKey:@"tag"];
    XCTAssertEqualObjects(tags, (@[@0, @1, @2]));
    NSDictionary *binding = [popup infoForBinding:NSSelectedTagBinding];
    XCTAssertEqualObjects(binding[NSObservedKeyPathKey],
                          @"self.preferences.appAppearance");

    MPPreferences *fresh = [self isolatedPreferences];
    XCTAssertEqualObjects(MPGet(fresh, @"appAppearance"), @0);
    XCTAssertNil(MPGet(fresh, @"applicationAppearance"));
}

// AC1b
- (void)testAppearanceChoiceAppliesFromPopupActionAndAtLaunch
{
    MPDocument *document = [self loadedDocument];
    NSWindow *window = document.windowControllers.firstObject.window;
    [self overlayDefaults:@{@"appAppearance": @2}];

    MPGeneralPreferencesViewController *pane =
        [[MPGeneralPreferencesViewController alloc] init];
    SEL action = NSSelectorFromString(@"changeAppAppearance:");
    XCTAssertTrue([pane respondsToSelector:action],
                  @"the General pane has no changeAppAppearance:");
    if ([pane respondsToSelector:action])
    {
        NSApp.appearance = MPAqua();
        [pane performSelector:action withObject:nil];
        XCTAssertTrue(MPIsDark(NSApp.effectiveAppearance),
                      @"the popup action must make the app dark");
        // A deferred window picks up the app appearance on the next run-loop turn.
        XCTAssertTrue(MPRunLoopUntil(1.0, ^BOOL{
                          return MPIsDark(window.effectiveAppearance);
                      }),
                      @"open windows must follow");
    }

    SEL launch = NSSelectorFromString(@"applicationWillFinishLaunching:");
    id delegate = NSApp.delegate;
    XCTAssertTrue([delegate respondsToSelector:launch],
                  @"the app delegate has no applicationWillFinishLaunching:");
    if ([delegate respondsToSelector:launch])
    {
        NSApp.appearance = MPAqua();
        [delegate performSelector:launch withObject:nil];
        XCTAssertTrue(MPIsDark(NSApp.effectiveAppearance),
                      @"launch must apply the stored appearance");
    }
}

#pragma mark - C2: paired themes

// AC2a
- (void)testPairedThemesOffUsesSingleThemesUnderEitherAppearance
{
    MPPreferences *prefs = [self isolatedPreferences];
    prefs.editorStyleName = kLightEditor;
    prefs.htmlStyleName = kLightStyle;
    MPSet(prefs, @"editorDarkStyleName", kDarkEditor);
    MPSet(prefs, @"htmlDarkStyleName", kDarkStyle);

    for (NSAppearance *appearance in @[MPAqua(), MPDarkAqua()])
    {
        NSApp.appearance = appearance;
        XCTAssertEqualObjects(MPGet(prefs, @"effectiveEditorStyleName"),
                              kLightEditor);
        XCTAssertEqualObjects(MPGet(prefs, @"effectiveHtmlStyleName"),
                              kLightStyle);
        MPSet(prefs, @"effectiveEditorStyleName", @"Solarized (Light)+");
        XCTAssertEqualObjects(prefs.editorStyleName, @"Solarized (Light)+");
        XCTAssertEqualObjects(MPGet(prefs, @"editorDarkStyleName"), kDarkEditor);
        prefs.editorStyleName = kLightEditor;
    }

    [self overlayDefaults:@{
        @"themesFollowAppearance": @NO,
        @"editorStyleName": kLightEditor, @"editorDarkStyleName": kDarkEditor,
        @"htmlStyleName": kLightStyle, @"htmlDarkStyleName": kDarkStyle,
    }];
    NSApp.appearance = MPAqua();
    MPDocument *document = [self loadedDocument];
    NSString *style = document.renderer.styleName;
    CGFloat brightness = MPBrightness([self editorBackgroundOfDocument:document]);
    NSApp.appearance = MPDarkAqua();
    XCTAssertEqualObjects(document.renderer.styleName, style);
    XCTAssertEqualWithAccuracy(
        MPBrightness([self editorBackgroundOfDocument:document]), brightness, 0.01);
}

// AC2b
- (void)testOpenDocumentSwitchesThemesWhenAppearanceChanges
{
    [self overlayPairedThemes];
    MPDocument *document = [self loadedDocument];
    XCTAssertEqualObjects(document.renderer.styleName, kLightStyle);
    XCTAssertGreaterThan(
        MPBrightness([self editorBackgroundOfDocument:document]), 0.5);

    NSApp.appearance = MPDarkAqua();
    XCTAssertEqualObjects(document.renderer.styleName, kDarkStyle,
                          @"the preview must re-render with the dark style");
    XCTAssertLessThan(
        MPBrightness([self editorBackgroundOfDocument:document]), 0.3,
        @"the editor must take the dark theme");

    NSApp.appearance = MPAqua();
    XCTAssertEqualObjects(document.renderer.styleName, kLightStyle);
    XCTAssertGreaterThan(
        MPBrightness([self editorBackgroundOfDocument:document]), 0.5);
}

// AC2b
- (void)testDarkDefaultsResolveToBundledThemes
{
    MPPreferences *prefs = [self isolatedPreferences];
    MPSet(prefs, @"themesFollowAppearance", @YES);
    NSApp.appearance = MPDarkAqua();

    NSString *editor = MPGet(prefs, @"effectiveEditorStyleName");
    NSString *html = MPGet(prefs, @"effectiveHtmlStyleName");
    XCTAssertEqualObjects(editor, @"GitHub Dark Default+");
    XCTAssertEqualObjects(html, @"Github2 (dark)");
    XCTAssertNotNil(MPThemePathForName(editor));
    XCTAssertNotNil(MPStylePathForName(html));
}

// AC2c
- (void)testChoosingThemeSetsTheHalfForTheCurrentAppearance
{
    MPPreferences *prefs = [self isolatedPreferences];
    MPSet(prefs, @"themesFollowAppearance", @YES);
    prefs.editorStyleName = kLightEditor;
    prefs.htmlStyleName = kLightStyle;
    MPSet(prefs, @"editorDarkStyleName", kDarkEditor);
    MPSet(prefs, @"htmlDarkStyleName", kDarkStyle);

    NSApp.appearance = MPDarkAqua();
    MPSet(prefs, @"effectiveEditorStyleName", @"Night Owl+");
    MPSet(prefs, @"effectiveHtmlStyleName", @"Solarized (Dark)");
    XCTAssertEqualObjects(MPGet(prefs, @"editorDarkStyleName"), @"Night Owl+");
    XCTAssertEqualObjects(MPGet(prefs, @"htmlDarkStyleName"), @"Solarized (Dark)");
    XCTAssertEqualObjects(prefs.editorStyleName, kLightEditor);
    XCTAssertEqualObjects(prefs.htmlStyleName, kLightStyle);

    NSApp.appearance = MPAqua();
    MPSet(prefs, @"effectiveEditorStyleName", @"Solarized (Light)+");
    MPSet(prefs, @"effectiveHtmlStyleName", @"Solarized (Light)");
    XCTAssertEqualObjects(prefs.editorStyleName, @"Solarized (Light)+");
    XCTAssertEqualObjects(prefs.htmlStyleName, @"Solarized (Light)");
    XCTAssertEqualObjects(MPGet(prefs, @"editorDarkStyleName"), @"Night Owl+");
    XCTAssertEqualObjects(MPGet(prefs, @"htmlDarkStyleName"), @"Solarized (Dark)");
}

// AC2d
- (void)testExportUsesThePreviewStyleInEffect
{
    [self overlayPairedThemes];
    MPDocument *document = [self loadedDocument];
    NSString *light = [NSString stringWithContentsOfFile:
        MPStylePathForName(kLightStyle) encoding:NSUTF8StringEncoding error:nil];
    NSString *dark = [NSString stringWithContentsOfFile:
        MPStylePathForName(kDarkStyle) encoding:NSUTF8StringEncoding error:nil];
    XCTAssertTrue(light.length && dark.length);

    NSString *html = [document.renderer HTMLForExportWithStyles:YES
                                                   highlighting:NO];
    XCTAssertTrue([html containsString:light], @"light export uses GitHub2");

    NSApp.appearance = MPDarkAqua();
    html = [document.renderer HTMLForExportWithStyles:YES highlighting:NO];
    XCTAssertTrue([html containsString:dark],
                  @"dark export must embed the dark style");
    XCTAssertFalse([html containsString:light]);
}

@end
