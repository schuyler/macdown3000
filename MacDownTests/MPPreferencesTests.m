//
//  MPPreferencesTests.m
//  MPPreferencesTests
//
//  Created by Tzu-ping Chung  on 6/06/2014.
//  Copyright (c) 2014 Tzu-ping Chung . All rights reserved.
//

#import <XCTest/XCTest.h>
#import "MPPreferences.h"
#import "hoedown_html_patch.h"

@interface MPPreferences (MigrationTesting)
+ (BOOL)migrateLegacyDomain:(NSString *)domain fromDefaults:(NSUserDefaults *)source
                toDefaults:(NSUserDefaults *)destination domain:(NSString *)destinationDomain timeout:(NSTimeInterval)seconds;
- (instancetype)initWithDefaults:(NSUserDefaults *)defaults domain:(NSString *)domain
                   legacyReader:(NSDictionary *(^)(void))reader;
- (NSString *)preferencesDomainName;
+ (dispatch_queue_t)legacyMigrationReadQueue;
@end

@interface MPDelayedDomainDefaults : NSUserDefaults
@property (nonatomic, strong) dispatch_semaphore_t releaseRead;
@property (nonatomic, strong) dispatch_semaphore_t completedRead;
@end
@implementation MPDelayedDomainDefaults
- (NSDictionary *)persistentDomainForName:(NSString *)name
{
    dispatch_semaphore_wait(self.releaseRead, DISPATCH_TIME_FOREVER);
    dispatch_semaphore_signal(self.completedRead);
    return @{@"htmlStyleName": @"late legacy", @"lateOnlyKey": @"must not be written"};
}
@end

@interface MPPreferencesTests : XCTestCase
@property MPPreferences *preferences;
@property NSDictionary *oldFontInfo;
@property BOOL oldAppearanceThemesFollowSystem;
@property NSString *oldEditorStyleName;
@property NSString *oldEditorLightStyleName;
@property NSString *oldEditorDarkStyleName;
@property NSString *oldHtmlStyleName;
@property NSString *oldHtmlLightStyleName;
@property NSString *oldHtmlDarkStyleName;
@end


@implementation MPPreferencesTests

- (void)setUp
{
    [super setUp];
    self.preferences = [MPPreferences sharedInstance];
    self.oldFontInfo = [self.preferences.editorBaseFontInfo copy];
    self.oldAppearanceThemesFollowSystem =
        self.preferences.appearanceThemesFollowSystem;
    self.oldEditorStyleName = [self.preferences.editorStyleName copy];
    self.oldEditorLightStyleName = [self.preferences.editorLightStyleName copy];
    self.oldEditorDarkStyleName = [self.preferences.editorDarkStyleName copy];
    self.oldHtmlStyleName = [self.preferences.htmlStyleName copy];
    self.oldHtmlLightStyleName = [self.preferences.htmlLightStyleName copy];
    self.oldHtmlDarkStyleName = [self.preferences.htmlDarkStyleName copy];
}

- (void)tearDown
{
    // Restore shared singleton state touched by these tests.
    self.preferences.editorBaseFontInfo = self.oldFontInfo;
    self.preferences.appearanceThemesFollowSystem =
        self.oldAppearanceThemesFollowSystem;
    self.preferences.editorStyleName = self.oldEditorStyleName;
    self.preferences.editorLightStyleName = self.oldEditorLightStyleName;
    self.preferences.editorDarkStyleName = self.oldEditorDarkStyleName;
    self.preferences.htmlStyleName = self.oldHtmlStyleName;
    self.preferences.htmlLightStyleName = self.oldHtmlLightStyleName;
    self.preferences.htmlDarkStyleName = self.oldHtmlDarkStyleName;
    [self.preferences synchronize];
    [super tearDown];
}

#pragma mark - Font Tests

- (void)testFont
{
    NSFont *font = [NSFont systemFontOfSize:[NSFont systemFontSize]];
    self.preferences.editorBaseFont = font;

    XCTAssertTrue([self.preferences synchronize],
                  @"Failed to synchronize user defaults.");

    NSFont *result = [self.preferences.editorBaseFont copy];
    XCTAssertEqualObjects(font, result,
                          @"Preferences not preserving font info correctly.");
}

- (void)testFontWithDifferentSizes
{
    // Test various font sizes
    CGFloat sizes[] = {10.0, 12.0, 14.0, 18.0, 24.0, 36.0};

    for (int i = 0; i < sizeof(sizes)/sizeof(sizes[0]); i++) {
        NSFont *font = [NSFont systemFontOfSize:sizes[i]];
        self.preferences.editorBaseFont = font;
        [self.preferences synchronize];

        CGFloat resultSize = self.preferences.editorBaseFontSize;
        XCTAssertEqualWithAccuracy(resultSize, sizes[i], 0.01,
                                   @"Font size should be preserved");
    }
}

- (void)testFontWithMonospaceFont
{
    NSFont *monoFont = [NSFont monospacedSystemFontOfSize:14.0 weight:NSFontWeightRegular];
    if (monoFont) {
        self.preferences.editorBaseFont = monoFont;
        [self.preferences synchronize];

        NSFont *result = self.preferences.editorBaseFont;
        XCTAssertNotNil(result, @"Should retrieve font");
        XCTAssertEqualWithAccuracy(result.pointSize, 14.0, 0.01, @"Size should match");
    }
}


#pragma mark - Boolean Preference Tests

- (void)testSyntaxHighlightingToggle
{
    // Save original
    BOOL original = self.preferences.htmlSyntaxHighlighting;

    // Toggle ON
    self.preferences.htmlSyntaxHighlighting = YES;
    XCTAssertTrue([self.preferences synchronize], @"Should sync");
    XCTAssertTrue(self.preferences.htmlSyntaxHighlighting, @"Should be ON");

    // Toggle OFF
    self.preferences.htmlSyntaxHighlighting = NO;
    XCTAssertTrue([self.preferences synchronize], @"Should sync");
    XCTAssertFalse(self.preferences.htmlSyntaxHighlighting, @"Should be OFF");

    // Restore
    self.preferences.htmlSyntaxHighlighting = original;
    [self.preferences synchronize];
}

- (void)testMathJaxToggle
{
    BOOL original = self.preferences.htmlMathJax;

    self.preferences.htmlMathJax = YES;
    [self.preferences synchronize];
    XCTAssertTrue(self.preferences.htmlMathJax, @"MathJax should be ON");

    self.preferences.htmlMathJax = NO;
    [self.preferences synchronize];
    XCTAssertFalse(self.preferences.htmlMathJax, @"MathJax should be OFF");

    // Restore
    self.preferences.htmlMathJax = original;
    [self.preferences synchronize];
}

- (void)testAutoSaveToggle
{
    BOOL original = self.preferences.editorAutoSave;

    self.preferences.editorAutoSave = YES;
    [self.preferences synchronize];
    XCTAssertTrue(self.preferences.editorAutoSave, @"Auto-save should be ON");

    self.preferences.editorAutoSave = NO;
    [self.preferences synchronize];
    XCTAssertFalse(self.preferences.editorAutoSave, @"Auto-save should be OFF");

    // Restore
    self.preferences.editorAutoSave = original;
    [self.preferences synchronize];
}

- (void)testUpdateIncludesPreReleasesToggle
{
    BOOL original = self.preferences.updateIncludesPreReleases;

    self.preferences.updateIncludesPreReleases = YES;
    [self.preferences synchronize];
    XCTAssertTrue(self.preferences.updateIncludesPreReleases,
                  @"Pre-release opt-in should be ON");

    self.preferences.updateIncludesPreReleases = NO;
    [self.preferences synchronize];
    XCTAssertFalse(self.preferences.updateIncludesPreReleases,
                   @"Pre-release opt-in should be OFF");

    self.preferences.updateIncludesPreReleases = original;
    [self.preferences synchronize];
}

- (void)testStartInPreviewModeToggle
{
    BOOL original = self.preferences.editorStartInPreviewMode;

    self.preferences.editorStartInPreviewMode = YES;
    [self.preferences synchronize];
    XCTAssertTrue(self.preferences.editorStartInPreviewMode,
                  @"Start in preview mode should be ON");

    self.preferences.editorStartInPreviewMode = NO;
    [self.preferences synchronize];
    XCTAssertFalse(self.preferences.editorStartInPreviewMode,
                   @"Start in preview mode should be OFF");

    // Restore
    self.preferences.editorStartInPreviewMode = original;
    [self.preferences synchronize];
}

- (void)testInvisibleCharactersToggle
{
    BOOL original = self.preferences.editorShowsInvisibleCharacters;

    self.preferences.editorShowsInvisibleCharacters = YES;
    [self.preferences synchronize];
    XCTAssertTrue(self.preferences.editorShowsInvisibleCharacters,
                  @"Invisible characters should be ON");

    self.preferences.editorShowsInvisibleCharacters = NO;
    [self.preferences synchronize];
    XCTAssertFalse(self.preferences.editorShowsInvisibleCharacters,
                   @"Invisible characters should be OFF");

    self.preferences.editorShowsInvisibleCharacters = original;
    [self.preferences synchronize];
}

- (void)testExtensionFlags
{
    // Save originals
    BOOL originalTables = self.preferences.extensionTables;
    BOOL originalStrike = self.preferences.extensionStrikethough;

    // Test table extension
    self.preferences.extensionTables = YES;
    [self.preferences synchronize];
    XCTAssertTrue(self.preferences.extensionTables, @"Tables should be ON");

    self.preferences.extensionTables = NO;
    [self.preferences synchronize];
    XCTAssertFalse(self.preferences.extensionTables, @"Tables should be OFF");

    // Test strikethrough extension
    self.preferences.extensionStrikethough = YES;
    [self.preferences synchronize];
    XCTAssertTrue(self.preferences.extensionStrikethough, @"Strikethrough should be ON");

    // Restore
    self.preferences.extensionTables = originalTables;
    self.preferences.extensionStrikethough = originalStrike;
    [self.preferences synchronize];
}


- (void)testHideHorizontalRulesFlagComposition
{
    BOOL original = self.preferences.htmlHideHorizontalRules;

    self.preferences.htmlHideHorizontalRules = YES;
    XCTAssertTrue((self.preferences.rendererFlags & HOEDOWN_HTML_HIDE_HORIZONTAL_RULES) != 0,
                  @"rendererFlags should include HOEDOWN_HTML_HIDE_HORIZONTAL_RULES when the preference is on");

    self.preferences.htmlHideHorizontalRules = NO;
    XCTAssertTrue((self.preferences.rendererFlags & HOEDOWN_HTML_HIDE_HORIZONTAL_RULES) == 0,
                  @"rendererFlags should not include HOEDOWN_HTML_HIDE_HORIZONTAL_RULES when the preference is off");

    self.preferences.htmlHideHorizontalRules = original;
}


#pragma mark - String Preference Tests

- (void)testStyleNamePersistence
{
    // Save original
    NSString *original = self.preferences.htmlStyleName;

    NSString *testStyleName = @"GitHub2";
    self.preferences.htmlStyleName = testStyleName;
    [self.preferences synchronize];

    NSString *result = self.preferences.htmlStyleName;
    XCTAssertEqualObjects(result, testStyleName, @"Style name should persist");

    // Restore
    self.preferences.htmlStyleName = original;
    [self.preferences synchronize];
}

- (void)testHighlightingThemeNamePersistence
{
    // Save original
    NSString *original = self.preferences.htmlHighlightingThemeName;

    NSString *testTheme = @"tomorrow";
    self.preferences.htmlHighlightingThemeName = testTheme;
    [self.preferences synchronize];

    NSString *result = self.preferences.htmlHighlightingThemeName;
    XCTAssertEqualObjects(result, testTheme, @"Theme name should persist");

    // Restore
    self.preferences.htmlHighlightingThemeName = original;
    [self.preferences synchronize];
}

- (void)testAppearanceThemePairsUseSingleThemeWhenDisabled
{
    self.preferences.appearanceThemesFollowSystem = NO;
    self.preferences.editorStyleName = @"Tomorrow+";
    self.preferences.editorLightStyleName = @"Solarized (Light)+";
    self.preferences.editorDarkStyleName = @"Mou Night+";
    self.preferences.htmlStyleName = @"GitHub2";
    self.preferences.htmlLightStyleName = @"Solarized (Light)";
    self.preferences.htmlDarkStyleName = @"Solarized (Dark)";

    XCTAssertEqualObjects(
        [self.preferences editorStyleNameForDarkAppearance:YES],
        @"Tomorrow+");
    XCTAssertEqualObjects(
        [self.preferences htmlStyleNameForDarkAppearance:YES],
        @"GitHub2");
}

- (void)testAppearanceThemePairsSelectLightAndDarkThemes
{
    self.preferences.appearanceThemesFollowSystem = YES;
    self.preferences.editorStyleName = @"Tomorrow+";
    self.preferences.editorLightStyleName = @"Solarized (Light)+";
    self.preferences.editorDarkStyleName = @"Mou Night+";
    self.preferences.htmlStyleName = @"GitHub2";
    self.preferences.htmlLightStyleName = @"Solarized (Light)";
    self.preferences.htmlDarkStyleName = @"Solarized (Dark)";

    XCTAssertEqualObjects(
        [self.preferences editorStyleNameForDarkAppearance:NO],
        @"Solarized (Light)+");
    XCTAssertEqualObjects(
        [self.preferences editorStyleNameForDarkAppearance:YES],
        @"Mou Night+");
    XCTAssertEqualObjects(
        [self.preferences htmlStyleNameForDarkAppearance:NO],
        @"Solarized (Light)");
    XCTAssertEqualObjects(
        [self.preferences htmlStyleNameForDarkAppearance:YES],
        @"Solarized (Dark)");
}

- (void)testAppearanceThemePairSettersUpdateCurrentFallback
{
    [self.preferences setEditorStyleName:@"Mou Night+"
                       forDarkAppearance:YES];
    [self.preferences setHtmlStyleName:@"Solarized (Dark)"
                     forDarkAppearance:YES];

    XCTAssertEqualObjects(self.preferences.editorDarkStyleName, @"Mou Night+");
    XCTAssertEqualObjects(self.preferences.editorStyleName, @"Mou Night+");
    XCTAssertEqualObjects(self.preferences.htmlDarkStyleName, @"Solarized (Dark)");
    XCTAssertEqualObjects(self.preferences.htmlStyleName, @"Solarized (Dark)");
}


#pragma mark - Singleton Tests

- (void)testSharedInstanceReturnsSameObject
{
    MPPreferences *instance1 = [MPPreferences sharedInstance];
    MPPreferences *instance2 = [MPPreferences sharedInstance];

    XCTAssertTrue(instance1 == instance2, @"Should return same singleton instance");
}


#pragma mark - Edge Cases

- (void)testNilFontInfoHandledGracefully
{
    // Setting font info to nil should not crash
    NSDictionary *original = self.preferences.editorBaseFontInfo;

    // This should not throw an exception
    XCTAssertNoThrow(self.preferences.editorBaseFontInfo = nil,
                     @"Setting nil font info should not throw");
    XCTAssertNoThrow([self.preferences synchronize],
                     @"Synchronize with nil font info should not throw");

    // Restore
    self.preferences.editorBaseFontInfo = original;
    [self.preferences synchronize];
}

- (void)testSynchronizeReturnsSuccess
{
    // Simple change and sync
    BOOL originalValue = self.preferences.htmlMathJax;
    self.preferences.htmlMathJax = !originalValue;

    BOOL success = [self.preferences synchronize];
    XCTAssertTrue(success, @"Synchronize should succeed");

    // Restore
    self.preferences.htmlMathJax = originalValue;
    [self.preferences synchronize];
}


#pragma mark - Numeric Preference Tests

- (void)testEditorInsetValues
{
    CGFloat original = self.preferences.editorHorizontalInset;

    CGFloat testInset = 25.0;
    self.preferences.editorHorizontalInset = testInset;
    [self.preferences synchronize];

    CGFloat result = self.preferences.editorHorizontalInset;
    XCTAssertEqualWithAccuracy(result, testInset, 0.01, @"Inset should persist");

    // Restore
    self.preferences.editorHorizontalInset = original;
    [self.preferences synchronize];
}

- (void)testEditorMaximumWidth
{
    CGFloat original = self.preferences.editorMaximumWidth;

    CGFloat testWidth = 800.0;
    self.preferences.editorMaximumWidth = testWidth;
    [self.preferences synchronize];

    CGFloat result = self.preferences.editorMaximumWidth;
    XCTAssertEqualWithAccuracy(result, testWidth, 0.01, @"Width should persist");

    // Restore
    self.preferences.editorMaximumWidth = original;
    [self.preferences synchronize];
}

- (void)testEditorLineSpacing
{
    CGFloat original = self.preferences.editorLineSpacing;

    CGFloat testSpacing = 1.5;
    self.preferences.editorLineSpacing = testSpacing;
    [self.preferences synchronize];

    CGFloat result = self.preferences.editorLineSpacing;
    XCTAssertEqualWithAccuracy(result, testSpacing, 0.01, @"Line spacing should persist");

    // Restore
    self.preferences.editorLineSpacing = original;
    [self.preferences synchronize];
}


#pragma mark - Checkbox/Task List Migration Tests

/**
 * Test that checkbox/task list is enabled by default for fresh installs.
 * Related to GitHub issue #269.
 */
- (void)testCheckboxEnabledByDefaultForFreshInstall
{
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];

    // Save original values
    NSNumber *originalTaskList = [defaults objectForKey:@"htmlTaskList"];
    NSNumber *originalMigrationFlag = [defaults objectForKey:@"MPDidApplyTaskListDefaultFix"];
    NSNumber *originalMigrationVersion = [defaults objectForKey:@"MPMigrationVersion"];

    // Simulate fresh install: remove the migration flag, version, and preference
    [defaults removeObjectForKey:@"MPDidApplyTaskListDefaultFix"];
    [defaults removeObjectForKey:@"MPDidApplySubstitutionDefaultsFix"];
    [defaults removeObjectForKey:@"MPMigrationVersion"];
    [defaults removeObjectForKey:@"htmlTaskList"];

    // Create a new preferences instance to trigger loadDefaultUserDefaults
    // Note: Since MPPreferences is a singleton, we call loadDefaultUserDefaults directly
    // by reinitializing - this simulates app launch
    MPPreferences *prefs = [[MPPreferences alloc] init];

    // After migration, htmlTaskList should be enabled
    XCTAssertTrue(prefs.htmlTaskList,
                  @"Checkbox/task list should be enabled by default for fresh installs");

    // Migration flag should be set (for backward compatibility)
    XCTAssertTrue([defaults boolForKey:@"MPDidApplyTaskListDefaultFix"],
                  @"Migration flag should be set after first run");

    // Restore original values
    if (originalMigrationFlag)
        [defaults setObject:originalMigrationFlag forKey:@"MPDidApplyTaskListDefaultFix"];
    else
        [defaults removeObjectForKey:@"MPDidApplyTaskListDefaultFix"];

    if (originalTaskList)
        [defaults setObject:originalTaskList forKey:@"htmlTaskList"];
    else
        [defaults removeObjectForKey:@"htmlTaskList"];

    if (originalMigrationVersion)
        [defaults setObject:originalMigrationVersion forKey:@"MPMigrationVersion"];
    else
        [defaults removeObjectForKey:@"MPMigrationVersion"];
}

/**
 * Test that checkbox migration applies to existing users who haven't set a preference.
 * Related to GitHub issue #269.
 */
- (void)testCheckboxMigrationAppliesWhenPreferenceUnset
{
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];

    // Save original values
    NSNumber *originalTaskList = [defaults objectForKey:@"htmlTaskList"];
    NSNumber *originalMigrationFlag = [defaults objectForKey:@"MPDidApplyTaskListDefaultFix"];
    NSNumber *originalMigrationVersion = [defaults objectForKey:@"MPMigrationVersion"];

    // Simulate existing user without migration: no flag, no version, no explicit preference
    [defaults removeObjectForKey:@"MPDidApplyTaskListDefaultFix"];
    [defaults removeObjectForKey:@"MPDidApplySubstitutionDefaultsFix"];
    [defaults removeObjectForKey:@"MPMigrationVersion"];
    [defaults removeObjectForKey:@"htmlTaskList"];

    // Trigger preferences loading
    MPPreferences *prefs = [[MPPreferences alloc] init];

    // htmlTaskList should now be enabled
    XCTAssertTrue(prefs.htmlTaskList,
                  @"Migration should enable checkbox for users without explicit preference");

    // Restore original values
    if (originalMigrationFlag)
        [defaults setObject:originalMigrationFlag forKey:@"MPDidApplyTaskListDefaultFix"];
    else
        [defaults removeObjectForKey:@"MPDidApplyTaskListDefaultFix"];

    if (originalTaskList)
        [defaults setObject:originalTaskList forKey:@"htmlTaskList"];
    else
        [defaults removeObjectForKey:@"htmlTaskList"];

    if (originalMigrationVersion)
        [defaults setObject:originalMigrationVersion forKey:@"MPMigrationVersion"];
    else
        [defaults removeObjectForKey:@"MPMigrationVersion"];
}

/**
 * Test that user's explicit choice to disable checkboxes is preserved after migration.
 * Related to GitHub issue #269.
 */
- (void)testCheckboxMigrationPreservesUserDisableChoice
{
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];

    // Save original values
    NSNumber *originalTaskList = [defaults objectForKey:@"htmlTaskList"];
    NSNumber *originalMigrationFlag = [defaults objectForKey:@"MPDidApplyTaskListDefaultFix"];
    NSNumber *originalMigrationVersion = [defaults objectForKey:@"MPMigrationVersion"];

    // Simulate user who has already had migration applied AND explicitly disabled
    // Use version 5 to indicate all migrations have been applied
    [defaults setInteger:5 forKey:@"MPMigrationVersion"];
    [defaults setBool:YES forKey:@"MPDidApplyTaskListDefaultFix"];
    [defaults setBool:NO forKey:@"htmlTaskList"];

    // Trigger preferences loading
    MPPreferences *prefs = [[MPPreferences alloc] init];

    // User's explicit disable choice should be preserved
    XCTAssertFalse(prefs.htmlTaskList,
                   @"User's explicit choice to disable checkbox should be preserved");

    // Restore original values
    if (originalMigrationFlag)
        [defaults setObject:originalMigrationFlag forKey:@"MPDidApplyTaskListDefaultFix"];
    else
        [defaults removeObjectForKey:@"MPDidApplyTaskListDefaultFix"];

    if (originalTaskList)
        [defaults setObject:originalTaskList forKey:@"htmlTaskList"];
    else
        [defaults removeObjectForKey:@"htmlTaskList"];

    if (originalMigrationVersion)
        [defaults setObject:originalMigrationVersion forKey:@"MPMigrationVersion"];
    else
        [defaults removeObjectForKey:@"MPMigrationVersion"];
}

/**
 * Test that migration flag prevents reapplication of defaults.
 * Related to GitHub issue #269.
 */
- (void)testCheckboxMigrationFlagPreventsReapplication
{
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];

    // Save original values
    NSNumber *originalTaskList = [defaults objectForKey:@"htmlTaskList"];
    NSNumber *originalMigrationFlag = [defaults objectForKey:@"MPDidApplyTaskListDefaultFix"];
    NSNumber *originalMigrationVersion = [defaults objectForKey:@"MPMigrationVersion"];

    // Set up: migration already applied (version 5), user explicitly disabled
    [defaults setInteger:5 forKey:@"MPMigrationVersion"];
    [defaults setBool:YES forKey:@"MPDidApplyTaskListDefaultFix"];
    [defaults setBool:NO forKey:@"htmlTaskList"];

    // Trigger preferences loading multiple times
    MPPreferences *prefs1 = [[MPPreferences alloc] init];
    XCTAssertFalse(prefs1.htmlTaskList, @"Should remain disabled after first load");

    MPPreferences *prefs2 = [[MPPreferences alloc] init];
    XCTAssertFalse(prefs2.htmlTaskList, @"Should remain disabled after second load");

    // Restore original values
    if (originalMigrationFlag)
        [defaults setObject:originalMigrationFlag forKey:@"MPDidApplyTaskListDefaultFix"];
    else
        [defaults removeObjectForKey:@"MPDidApplyTaskListDefaultFix"];

    if (originalTaskList)
        [defaults setObject:originalTaskList forKey:@"htmlTaskList"];
    else
        [defaults removeObjectForKey:@"htmlTaskList"];

    if (originalMigrationVersion)
        [defaults setObject:originalMigrationVersion forKey:@"MPMigrationVersion"];
    else
        [defaults removeObjectForKey:@"MPMigrationVersion"];
}

#pragma mark - Text Substitution Defaults (Issue #263)

/**
 * Verify automatic dash substitution is disabled by default.
 * This prevents --- horizontal rules from being converted to em-dash.
 * Regression test for Issue #263.
 */
- (void)testAutomaticDashSubstitutionDisabledByDefault
{
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    // If the key doesn't exist, the default in MPEditorKeysToObserve() is @NO
    BOOL value = [defaults boolForKey:@"editorAutomaticDashSubstitutionEnabled"];
    XCTAssertFalse(value, @"Smart dashes should be disabled by default to preserve markdown syntax");
}

/**
 * Verify automatic quote substitution is disabled by default.
 * Regression test for Issue #263.
 */
- (void)testAutomaticQuoteSubstitutionDisabledByDefault
{
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    BOOL value = [defaults boolForKey:@"editorAutomaticQuoteSubstitutionEnabled"];
    XCTAssertFalse(value, @"Smart quotes should be disabled by default");
}

/**
 * Verify automatic text replacement is disabled by default.
 * Regression test for Issue #263.
 */
- (void)testAutomaticTextReplacementDisabledByDefault
{
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    BOOL value = [defaults boolForKey:@"editorAutomaticTextReplacementEnabled"];
    XCTAssertFalse(value, @"Text replacement should be disabled by default");
}

/**
 * Verify automatic spelling correction is disabled by default.
 * Regression test for Issue #263.
 */
- (void)testAutomaticSpellingCorrectionDisabledByDefault
{
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    BOOL value = [defaults boolForKey:@"editorAutomaticSpellingCorrectionEnabled"];
    XCTAssertFalse(value, @"Spelling correction should be disabled by default");
}


#pragma mark - Version-Based Migration System Tests (Issue #293)

/**
 * Test that fresh installations get the current migration version set.
 * Related to GitHub issue #293.
 */
- (void)testFreshInstallGetsCurrentMigrationVersion
{
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];

    // Save original values
    NSNumber *originalVersion = [defaults objectForKey:@"MPMigrationVersion"];
    NSNumber *originalSubstitutionFlag = [defaults objectForKey:@"MPDidApplySubstitutionDefaultsFix"];
    NSNumber *originalTaskListFlag = [defaults objectForKey:@"MPDidApplyTaskListDefaultFix"];
    NSNumber *originalIntraEmphasis = [defaults objectForKey:@"extensionIntraEmphasis"];

    // Simulate fresh install: remove all migration-related keys
    [defaults removeObjectForKey:@"MPMigrationVersion"];
    [defaults removeObjectForKey:@"MPDidApplySubstitutionDefaultsFix"];
    [defaults removeObjectForKey:@"MPDidApplyTaskListDefaultFix"];
    [defaults removeObjectForKey:@"extensionIntraEmphasis"];

    // Create new preferences instance
    MPPreferences *prefs = [[MPPreferences alloc] init];

    // Fresh install should set migration version to current (6)
    NSInteger version = [defaults integerForKey:@"MPMigrationVersion"];
    XCTAssertEqual(version, 6,
                   @"Fresh installation should set migration version to 6");

    // Intra-emphasis should be disabled
    XCTAssertFalse(prefs.extensionIntraEmphasis,
                   @"Fresh install should have intra-emphasis disabled");

    // Restore original values
    if (originalVersion)
        [defaults setObject:originalVersion forKey:@"MPMigrationVersion"];
    else
        [defaults removeObjectForKey:@"MPMigrationVersion"];

    if (originalSubstitutionFlag)
        [defaults setObject:originalSubstitutionFlag forKey:@"MPDidApplySubstitutionDefaultsFix"];
    else
        [defaults removeObjectForKey:@"MPDidApplySubstitutionDefaultsFix"];

    if (originalTaskListFlag)
        [defaults setObject:originalTaskListFlag forKey:@"MPDidApplyTaskListDefaultFix"];
    else
        [defaults removeObjectForKey:@"MPDidApplyTaskListDefaultFix"];

    if (originalIntraEmphasis)
        [defaults setObject:originalIntraEmphasis forKey:@"extensionIntraEmphasis"];
    else
        [defaults removeObjectForKey:@"extensionIntraEmphasis"];
}

/**
 * Test that users with only substitution flag get inferred version 1.
 * Migrations 2 and 3 should be applied.
 * Related to GitHub issue #293.
 */
- (void)testMigrationFromLegacySubstitutionFlagOnly
{
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];

    // Save original values
    NSNumber *originalVersion = [defaults objectForKey:@"MPMigrationVersion"];
    NSNumber *originalSubstitutionFlag = [defaults objectForKey:@"MPDidApplySubstitutionDefaultsFix"];
    NSNumber *originalTaskListFlag = [defaults objectForKey:@"MPDidApplyTaskListDefaultFix"];
    NSNumber *originalIntraEmphasis = [defaults objectForKey:@"extensionIntraEmphasis"];
    NSNumber *originalTaskList = [defaults objectForKey:@"htmlTaskList"];

    // Simulate user at version 1: only substitution flag set
    [defaults removeObjectForKey:@"MPMigrationVersion"];
    [defaults setBool:YES forKey:@"MPDidApplySubstitutionDefaultsFix"];
    [defaults removeObjectForKey:@"MPDidApplyTaskListDefaultFix"];
    [defaults setBool:YES forKey:@"extensionIntraEmphasis"];  // Old default
    [defaults removeObjectForKey:@"htmlTaskList"];

    // Trigger initialization
    MPPreferences *prefs = [[MPPreferences alloc] init];

    // Migration version should be updated to 6
    NSInteger version = [defaults integerForKey:@"MPMigrationVersion"];
    XCTAssertEqual(version, 6,
                   @"Migration version should be updated to 6");

    // Version 2 migration: task list should be enabled
    XCTAssertTrue(prefs.htmlTaskList,
                  @"Task list migration (v2) should be applied");

    // Version 3 migration: intra-emphasis should be disabled
    XCTAssertFalse(prefs.extensionIntraEmphasis,
                   @"Intra-emphasis migration (v3) should be applied");

    // Restore original values
    if (originalVersion)
        [defaults setObject:originalVersion forKey:@"MPMigrationVersion"];
    else
        [defaults removeObjectForKey:@"MPMigrationVersion"];

    if (originalSubstitutionFlag)
        [defaults setObject:originalSubstitutionFlag forKey:@"MPDidApplySubstitutionDefaultsFix"];
    else
        [defaults removeObjectForKey:@"MPDidApplySubstitutionDefaultsFix"];

    if (originalTaskListFlag)
        [defaults setObject:originalTaskListFlag forKey:@"MPDidApplyTaskListDefaultFix"];
    else
        [defaults removeObjectForKey:@"MPDidApplyTaskListDefaultFix"];

    if (originalIntraEmphasis)
        [defaults setObject:originalIntraEmphasis forKey:@"extensionIntraEmphasis"];
    else
        [defaults removeObjectForKey:@"extensionIntraEmphasis"];

    if (originalTaskList)
        [defaults setObject:originalTaskList forKey:@"htmlTaskList"];
    else
        [defaults removeObjectForKey:@"htmlTaskList"];
}

/**
 * Test that users with both legacy flags get inferred version 2.
 * Only migration 3 should be applied.
 * Related to GitHub issue #293.
 */
- (void)testMigrationFromBothLegacyFlags
{
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];

    // Save original values
    NSNumber *originalVersion = [defaults objectForKey:@"MPMigrationVersion"];
    NSNumber *originalSubstitutionFlag = [defaults objectForKey:@"MPDidApplySubstitutionDefaultsFix"];
    NSNumber *originalTaskListFlag = [defaults objectForKey:@"MPDidApplyTaskListDefaultFix"];
    NSNumber *originalIntraEmphasis = [defaults objectForKey:@"extensionIntraEmphasis"];

    // Simulate user at version 2: both legacy flags set
    [defaults removeObjectForKey:@"MPMigrationVersion"];
    [defaults setBool:YES forKey:@"MPDidApplySubstitutionDefaultsFix"];
    [defaults setBool:YES forKey:@"MPDidApplyTaskListDefaultFix"];
    [defaults setBool:YES forKey:@"extensionIntraEmphasis"];  // Old default

    // Trigger initialization
    MPPreferences *prefs = [[MPPreferences alloc] init];

    // Migration version should be updated to 6
    NSInteger version = [defaults integerForKey:@"MPMigrationVersion"];
    XCTAssertEqual(version, 6,
                   @"Migration version should be updated to 6");

    // Version 3 migration: intra-emphasis should be disabled
    XCTAssertFalse(prefs.extensionIntraEmphasis,
                   @"Intra-emphasis migration (v3) should be applied");

    // Restore original values
    if (originalVersion)
        [defaults setObject:originalVersion forKey:@"MPMigrationVersion"];
    else
        [defaults removeObjectForKey:@"MPMigrationVersion"];

    if (originalSubstitutionFlag)
        [defaults setObject:originalSubstitutionFlag forKey:@"MPDidApplySubstitutionDefaultsFix"];
    else
        [defaults removeObjectForKey:@"MPDidApplySubstitutionDefaultsFix"];

    if (originalTaskListFlag)
        [defaults setObject:originalTaskListFlag forKey:@"MPDidApplyTaskListDefaultFix"];
    else
        [defaults removeObjectForKey:@"MPDidApplyTaskListDefaultFix"];

    if (originalIntraEmphasis)
        [defaults setObject:originalIntraEmphasis forKey:@"extensionIntraEmphasis"];
    else
        [defaults removeObjectForKey:@"extensionIntraEmphasis"];
}

/**
 * Test that explicit migration version takes precedence over legacy flags.
 * Related to GitHub issue #293.
 */
- (void)testExplicitMigrationVersionTakesPrecedence
{
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];

    // Save original values
    NSNumber *originalVersion = [defaults objectForKey:@"MPMigrationVersion"];
    NSNumber *originalSubstitutionFlag = [defaults objectForKey:@"MPDidApplySubstitutionDefaultsFix"];
    NSNumber *originalTaskListFlag = [defaults objectForKey:@"MPDidApplyTaskListDefaultFix"];
    NSNumber *originalIntraEmphasis = [defaults objectForKey:@"extensionIntraEmphasis"];

    // Set explicit version 5 - should skip all migrations even if legacy flags missing
    [defaults setInteger:5 forKey:@"MPMigrationVersion"];
    [defaults removeObjectForKey:@"MPDidApplySubstitutionDefaultsFix"];
    [defaults removeObjectForKey:@"MPDidApplyTaskListDefaultFix"];
    [defaults setBool:YES forKey:@"extensionIntraEmphasis"];  // User has it enabled

    // Trigger initialization
    MPPreferences *prefs = [[MPPreferences alloc] init];

    // Version 3 should NOT apply any migrations - user's choice preserved
    XCTAssertTrue(prefs.extensionIntraEmphasis,
                  @"Explicit version 5 should not change user's intra-emphasis setting");

    // Restore original values
    if (originalVersion)
        [defaults setObject:originalVersion forKey:@"MPMigrationVersion"];
    else
        [defaults removeObjectForKey:@"MPMigrationVersion"];

    if (originalSubstitutionFlag)
        [defaults setObject:originalSubstitutionFlag forKey:@"MPDidApplySubstitutionDefaultsFix"];
    else
        [defaults removeObjectForKey:@"MPDidApplySubstitutionDefaultsFix"];

    if (originalTaskListFlag)
        [defaults setObject:originalTaskListFlag forKey:@"MPDidApplyTaskListDefaultFix"];
    else
        [defaults removeObjectForKey:@"MPDidApplyTaskListDefaultFix"];

    if (originalIntraEmphasis)
        [defaults setObject:originalIntraEmphasis forKey:@"extensionIntraEmphasis"];
    else
        [defaults removeObjectForKey:@"extensionIntraEmphasis"];
}


#pragma mark - Intra-Emphasis Migration Tests (Issue #293)

/**
 * Test that intra-emphasis is disabled by default for fresh installs.
 * This prevents underscore filenames from being italicized.
 * Related to GitHub issue #293.
 */
- (void)testIntraEmphasisDisabledByDefaultForFreshInstall
{
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];

    // Save original values
    NSNumber *originalIntraEmphasis = [defaults objectForKey:@"extensionIntraEmphasis"];
    NSNumber *originalVersion = [defaults objectForKey:@"MPMigrationVersion"];

    // Simulate fresh install
    [defaults removeObjectForKey:@"extensionIntraEmphasis"];
    [defaults removeObjectForKey:@"MPMigrationVersion"];
    [defaults removeObjectForKey:@"MPDidApplySubstitutionDefaultsFix"];
    [defaults removeObjectForKey:@"MPDidApplyTaskListDefaultFix"];

    // Create new preferences instance
    MPPreferences *prefs = [[MPPreferences alloc] init];

    // Fresh install should have intra-emphasis DISABLED
    XCTAssertFalse(prefs.extensionIntraEmphasis,
                   @"Fresh install should have intra-emphasis disabled (Issue #293)");

    // Restore originals
    if (originalIntraEmphasis)
        [defaults setObject:originalIntraEmphasis forKey:@"extensionIntraEmphasis"];
    else
        [defaults removeObjectForKey:@"extensionIntraEmphasis"];

    if (originalVersion)
        [defaults setObject:originalVersion forKey:@"MPMigrationVersion"];
    else
        [defaults removeObjectForKey:@"MPMigrationVersion"];
}

/**
 * Test that existing users at version 2 get migrated to disabled intra-emphasis.
 * Related to GitHub issue #293.
 */
- (void)testExistingUserAtVersion2GetsMigrated
{
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];

    // Save original values
    NSNumber *originalVersion = [defaults objectForKey:@"MPMigrationVersion"];
    NSNumber *originalIntraEmphasis = [defaults objectForKey:@"extensionIntraEmphasis"];

    // Simulate existing user at migration version 2 with intra-emphasis enabled
    [defaults setInteger:2 forKey:@"MPMigrationVersion"];
    [defaults setBool:YES forKey:@"extensionIntraEmphasis"];

    // Trigger initialization
    MPPreferences *prefs = [[MPPreferences alloc] init];

    // Migration should disable intra-emphasis
    XCTAssertFalse(prefs.extensionIntraEmphasis,
                   @"Version 3 migration should disable intra-emphasis for existing users");

    // Migration version should be updated to 6
    NSInteger version = [defaults integerForKey:@"MPMigrationVersion"];
    XCTAssertEqual(version, 6,
                   @"Migration version should be updated to 6 after migration");

    // Restore original values
    if (originalVersion)
        [defaults setObject:originalVersion forKey:@"MPMigrationVersion"];
    else
        [defaults removeObjectForKey:@"MPMigrationVersion"];

    if (originalIntraEmphasis)
        [defaults setObject:originalIntraEmphasis forKey:@"extensionIntraEmphasis"];
    else
        [defaults removeObjectForKey:@"extensionIntraEmphasis"];
}

/**
 * Test that user can re-enable intra-emphasis after migration and it persists.
 * Related to GitHub issue #293.
 */
- (void)testUserCanReEnableIntraEmphasisAfterMigration
{
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];

    // Save original values
    NSNumber *originalVersion = [defaults objectForKey:@"MPMigrationVersion"];
    NSNumber *originalIntraEmphasis = [defaults objectForKey:@"extensionIntraEmphasis"];

    // Simulate fully migrated user who then re-enabled the setting
    [defaults setInteger:5 forKey:@"MPMigrationVersion"];
    [defaults setBool:YES forKey:@"extensionIntraEmphasis"];  // User chose to enable

    // Trigger initialization
    MPPreferences *prefs = [[MPPreferences alloc] init];

    // User's explicit choice should be preserved
    XCTAssertTrue(prefs.extensionIntraEmphasis,
                  @"Already migrated user's choice to enable intra-emphasis should be preserved");

    // Restore original values
    if (originalVersion)
        [defaults setObject:originalVersion forKey:@"MPMigrationVersion"];
    else
        [defaults removeObjectForKey:@"MPMigrationVersion"];

    if (originalIntraEmphasis)
        [defaults setObject:originalIntraEmphasis forKey:@"extensionIntraEmphasis"];
    else
        [defaults removeObjectForKey:@"extensionIntraEmphasis"];
}

/**
 * Test that migration only applies once and doesn't reapply on subsequent launches.
 * Related to GitHub issue #293.
 */
- (void)testMigrationOnlyAppliesOnce
{
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];

    // Save original values
    NSNumber *originalVersion = [defaults objectForKey:@"MPMigrationVersion"];
    NSNumber *originalIntraEmphasis = [defaults objectForKey:@"extensionIntraEmphasis"];

    // Set up pre-migration state (version 2)
    [defaults setInteger:2 forKey:@"MPMigrationVersion"];
    [defaults setBool:YES forKey:@"extensionIntraEmphasis"];

    // First launch - migration applies
    MPPreferences *prefs1 = [[MPPreferences alloc] init];
    XCTAssertFalse(prefs1.extensionIntraEmphasis, @"First launch should migrate");

    // User re-enables
    prefs1.extensionIntraEmphasis = YES;
    [prefs1 synchronize];

    // Second launch - migration should NOT reapply
    MPPreferences *prefs2 = [[MPPreferences alloc] init];
    XCTAssertTrue(prefs2.extensionIntraEmphasis,
                  @"Second launch should not reapply migration - user choice preserved");

    // Restore original values
    if (originalVersion)
        [defaults setObject:originalVersion forKey:@"MPMigrationVersion"];
    else
        [defaults removeObjectForKey:@"MPMigrationVersion"];

    if (originalIntraEmphasis)
        [defaults setObject:originalIntraEmphasis forKey:@"extensionIntraEmphasis"];
    else
        [defaults removeObjectForKey:@"extensionIntraEmphasis"];
}

/**
 * Test that migration preserves already disabled intra-emphasis.
 * Related to GitHub issue #293.
 */
- (void)testMigrationPreservesAlreadyDisabledIntraEmphasis
{
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];

    // Save original values
    NSNumber *originalVersion = [defaults objectForKey:@"MPMigrationVersion"];
    NSNumber *originalIntraEmphasis = [defaults objectForKey:@"extensionIntraEmphasis"];

    // User at v2 who already manually disabled intra-emphasis
    [defaults setInteger:2 forKey:@"MPMigrationVersion"];
    [defaults setBool:NO forKey:@"extensionIntraEmphasis"];  // Already disabled

    // Trigger initialization
    MPPreferences *prefs = [[MPPreferences alloc] init];

    // Migration should keep it disabled (not re-enable)
    XCTAssertFalse(prefs.extensionIntraEmphasis,
                   @"Migration should not re-enable already disabled intra-emphasis");

    // Restore original values
    if (originalVersion)
        [defaults setObject:originalVersion forKey:@"MPMigrationVersion"];
    else
        [defaults removeObjectForKey:@"MPMigrationVersion"];

    if (originalIntraEmphasis)
        [defaults setObject:originalIntraEmphasis forKey:@"extensionIntraEmphasis"];
    else
        [defaults removeObjectForKey:@"extensionIntraEmphasis"];
}

/**
 * Test that existing users at version 4 get editorAutoSave defaulted to YES.
 */
- (void)testAutoSaveMigrationDefaultsToYes
{
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];

    // Save original values
    NSNumber *originalVersion = [defaults objectForKey:@"MPMigrationVersion"];
    NSNumber *originalAutoSave = [defaults objectForKey:@"editorAutoSave"];

    // Simulate user at version 4 (pre-autosave preference)
    [defaults setInteger:4 forKey:@"MPMigrationVersion"];
    [defaults removeObjectForKey:@"editorAutoSave"];

    // Trigger initialization
    MPPreferences *prefs = [[MPPreferences alloc] init];

    // Migration 5 should set editorAutoSave to YES
    XCTAssertTrue(prefs.editorAutoSave,
                  @"Migration should default editorAutoSave to YES for existing users");

    // Migration version should be updated to 6
    NSInteger version = [defaults integerForKey:@"MPMigrationVersion"];
    XCTAssertEqual(version, 6,
                   @"Migration version should be updated to 6");

    // Restore original values
    if (originalVersion)
        [defaults setObject:originalVersion forKey:@"MPMigrationVersion"];
    else
        [defaults removeObjectForKey:@"MPMigrationVersion"];

    if (originalAutoSave)
        [defaults setObject:originalAutoSave forKey:@"editorAutoSave"];
    else
        [defaults removeObjectForKey:@"editorAutoSave"];
}

/**
 * Test that future version numbers are handled gracefully (skip migrations).
 * Related to GitHub issue #293.
 */
- (void)testFutureVersionSkipsMigrations
{
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];

    // Save original values
    NSNumber *originalVersion = [defaults objectForKey:@"MPMigrationVersion"];
    NSNumber *originalIntraEmphasis = [defaults objectForKey:@"extensionIntraEmphasis"];

    // Simulate higher version (e.g., downgrade scenario)
    [defaults setInteger:99 forKey:@"MPMigrationVersion"];
    [defaults setBool:YES forKey:@"extensionIntraEmphasis"];

    // Trigger initialization
    MPPreferences *prefs = [[MPPreferences alloc] init];

    // Should NOT apply any migrations
    XCTAssertTrue(prefs.extensionIntraEmphasis,
                  @"Future version should not apply any migrations");

    XCTAssertEqual([defaults integerForKey:@"MPMigrationVersion"], 99,
                   @"Downgrading must preserve the migration marker of a newer app");

    // Restore original values
    if (originalVersion)
        [defaults setObject:originalVersion forKey:@"MPMigrationVersion"];
    else
        [defaults removeObjectForKey:@"MPMigrationVersion"];

    if (originalIntraEmphasis)
        [defaults setObject:originalIntraEmphasis forKey:@"extensionIntraEmphasis"];
    else
        [defaults removeObjectForKey:@"extensionIntraEmphasis"];
}


#pragma mark - Front Matter Migration Tests (Issue #307)

/**
 * Test that migration v3 enables htmlDetectFrontMatter for existing users at v2.
 * Related to GitHub issue #307.
 */
- (void)testMigrationV3EnablesFrontMatterDetection
{
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];

    // Save original values
    NSNumber *originalVersion = [defaults objectForKey:@"MPMigrationVersion"];
    NSNumber *originalFrontMatter = [defaults objectForKey:@"htmlDetectFrontMatter"];
    NSNumber *originalIntraEmphasis = [defaults objectForKey:@"extensionIntraEmphasis"];

    // Simulate existing user at version 2
    [defaults setInteger:2 forKey:@"MPMigrationVersion"];
    [defaults removeObjectForKey:@"htmlDetectFrontMatter"];
    [defaults setBool:YES forKey:@"extensionIntraEmphasis"];

    MPPreferences *prefs = [[MPPreferences alloc] init];

    XCTAssertTrue(prefs.htmlDetectFrontMatter,
                  @"Migration v3 should enable front matter detection");

    // Restore
    if (originalVersion)
        [defaults setObject:originalVersion forKey:@"MPMigrationVersion"];
    else
        [defaults removeObjectForKey:@"MPMigrationVersion"];

    if (originalFrontMatter)
        [defaults setObject:originalFrontMatter forKey:@"htmlDetectFrontMatter"];
    else
        [defaults removeObjectForKey:@"htmlDetectFrontMatter"];

    if (originalIntraEmphasis)
        [defaults setObject:originalIntraEmphasis forKey:@"extensionIntraEmphasis"];
    else
        [defaults removeObjectForKey:@"extensionIntraEmphasis"];
}

/**
 * Test that already-migrated users at version 3 preserve their explicit choice.
 * Related to GitHub issue #307.
 */
- (void)testMigrationPreservesUserFrontMatterDisableChoice
{
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];

    NSNumber *originalVersion = [defaults objectForKey:@"MPMigrationVersion"];
    NSNumber *originalFrontMatter = [defaults objectForKey:@"htmlDetectFrontMatter"];

    // Simulate user who was migrated to v3 then disabled the preference
    [defaults setInteger:3 forKey:@"MPMigrationVersion"];
    [defaults setBool:NO forKey:@"htmlDetectFrontMatter"];

    MPPreferences *prefs = [[MPPreferences alloc] init];

    XCTAssertFalse(prefs.htmlDetectFrontMatter,
                   @"User's choice to disable front matter should be preserved");

    // Restore
    if (originalVersion)
        [defaults setObject:originalVersion forKey:@"MPMigrationVersion"];
    else
        [defaults removeObjectForKey:@"MPMigrationVersion"];

    if (originalFrontMatter)
        [defaults setObject:originalFrontMatter forKey:@"htmlDetectFrontMatter"];
    else
        [defaults removeObjectForKey:@"htmlDetectFrontMatter"];
}

/**
 * Test that fresh installs get front matter detection enabled.
 * Related to GitHub issue #307.
 */
- (void)testFreshInstallGetsFrontMatterEnabled
{
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];

    NSNumber *originalVersion = [defaults objectForKey:@"MPMigrationVersion"];
    NSNumber *originalFrontMatter = [defaults objectForKey:@"htmlDetectFrontMatter"];
    NSNumber *originalSubstitutionFlag = [defaults objectForKey:@"MPDidApplySubstitutionDefaultsFix"];
    NSNumber *originalTaskListFlag = [defaults objectForKey:@"MPDidApplyTaskListDefaultFix"];

    [defaults removeObjectForKey:@"MPMigrationVersion"];
    [defaults removeObjectForKey:@"MPDidApplySubstitutionDefaultsFix"];
    [defaults removeObjectForKey:@"MPDidApplyTaskListDefaultFix"];
    [defaults removeObjectForKey:@"htmlDetectFrontMatter"];

    MPPreferences *prefs = [[MPPreferences alloc] init];

    XCTAssertTrue(prefs.htmlDetectFrontMatter,
                  @"Fresh install should have front matter detection enabled via migration");

    // Restore
    if (originalVersion)
        [defaults setObject:originalVersion forKey:@"MPMigrationVersion"];
    else
        [defaults removeObjectForKey:@"MPMigrationVersion"];

    if (originalFrontMatter)
        [defaults setObject:originalFrontMatter forKey:@"htmlDetectFrontMatter"];
    else
        [defaults removeObjectForKey:@"htmlDetectFrontMatter"];

    if (originalSubstitutionFlag)
        [defaults setObject:originalSubstitutionFlag forKey:@"MPDidApplySubstitutionDefaultsFix"];
    else
        [defaults removeObjectForKey:@"MPDidApplySubstitutionDefaultsFix"];

    if (originalTaskListFlag)
        [defaults setObject:originalTaskListFlag forKey:@"MPDidApplyTaskListDefaultFix"];
    else
        [defaults removeObjectForKey:@"MPDidApplyTaskListDefaultFix"];
}

- (void)testLegacyMigrationUsesOnlyPersistentDomainAndPreservesCurrentChoice
{
    NSString *legacy = [@"audit.legacy." stringByAppendingString:NSUUID.UUID.UUIDString];
    NSString *current = [@"audit.current." stringByAppendingString:NSUUID.UUID.UUIDString];
    NSUserDefaults *source = [[NSUserDefaults alloc] initWithSuiteName:legacy];
    NSUserDefaults *destination = [[NSUserDefaults alloc] initWithSuiteName:current];
    NSString *inherited = [@"audit.inherited." stringByAppendingString:NSUUID.UUID.UUIDString];
    [source setPersistentDomain:@{@"auditInheritedKey": @"must not migrate"} forName:inherited];
    [source addSuiteNamed:inherited];
    @try
    {
        [source setPersistentDomain:@{@"htmlStyleName": @"old", @"editorMaximumWidth": @800,
                                      @"AppleIgnored": @YES} forName:legacy];
        [destination setObject:@"chosen" forKey:@"htmlStyleName"];
        XCTAssertTrue([MPPreferences migrateLegacyDomain:legacy fromDefaults:source
                                             toDefaults:destination domain:current timeout:2]);
        XCTAssertEqualObjects([destination objectForKey:@"htmlStyleName"], @"chosen");
        XCTAssertEqualObjects([destination objectForKey:@"editorMaximumWidth"], @800);
        XCTAssertNil([destination persistentDomainForName:current][@"auditInheritedKey"]);
        XCTAssertNil([destination persistentDomainForName:current][@"AppleIgnored"]);
    }
    @finally
    {
        [source removeSuiteNamed:inherited];
        [source removePersistentDomainForName:inherited];
        [source removePersistentDomainForName:legacy];
        [destination removePersistentDomainForName:current];
    }
}

- (void)testTimedOutMigrationNeverWritesLateResult
{
    NSString *suite = [@"audit.timeout." stringByAppendingString:NSUUID.UUID.UUIDString];
    NSUserDefaults *destination = [[NSUserDefaults alloc] initWithSuiteName:suite];
    MPDelayedDomainDefaults *source = [[MPDelayedDomainDefaults alloc] initWithSuiteName:suite];
    source.releaseRead = dispatch_semaphore_create(0);
    source.completedRead = dispatch_semaphore_create(0);
    @try
    {
        XCTAssertFalse([MPPreferences migrateLegacyDomain:suite fromDefaults:source
                                              toDefaults:destination domain:suite timeout:0.01]);
        [destination setObject:@"chosen after timeout" forKey:@"htmlStyleName"];
        dispatch_semaphore_signal(source.releaseRead);
        XCTAssertEqual(dispatch_semaphore_wait(source.completedRead,
                        dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC)), 0);
        XCTestExpectation *workerFinished = [self expectationWithDescription:@"Reader worker finished"];
        dispatch_async([MPPreferences legacyMigrationReadQueue], ^{ [workerFinished fulfill]; });
        [self waitForExpectations:@[workerFinished] timeout:2];
        XCTAssertEqualObjects([destination objectForKey:@"htmlStyleName"], @"chosen after timeout");
        XCTAssertNil([destination persistentDomainForName:suite][@"lateOnlyKey"]);
    }
    @finally
    {
        dispatch_semaphore_signal(source.releaseRead);
        [destination removePersistentDomainForName:suite];
    }
}

- (void)testPendingMigrationKeepsDefaultsTransientAndRestoresOnlyUnchosenSettings
{
    for (NSNumber *chooseDuringRead in @[@NO, @YES]) {
        NSString *startupDomain = [@"migration.startup." stringByAppendingString:NSUUID.UUID.UUIDString];
        NSUserDefaults *startupDefaults = [[NSUserDefaults alloc] initWithSuiteName:startupDomain];
        NSDictionary *registration = [startupDefaults volatileDomainForName:NSRegistrationDomain];
        dispatch_semaphore_t release = dispatch_semaphore_create(0);
        XCTestExpectation *readEntered = [self expectationWithDescription:@"Startup read remains in background"];
        @try {
            if (!chooseDuringRead.boolValue) {
                [startupDefaults setDouble:1.5 forKey:@"documentZoomLevel"];
                [startupDefaults setBool:NO forKey:@"htmlTaskList"];
                [startupDefaults setBool:NO forKey:@"editorAutoSave"];
                [startupDefaults setBool:YES forKey:@"editorAutomaticDashSubstitutionEnabled"];
            }
            MPPreferences *preferences = [[MPPreferences alloc] initWithDefaults:startupDefaults
                domain:startupDomain legacyReader:^NSDictionary *{
                    [readEntered fulfill];
                    dispatch_semaphore_wait(release, DISPATCH_TIME_FOREVER);
                    return @{@"htmlStyleName": @"legacy preview", @"editorStyleName": @"legacy editor",
                             @"editorBaseFontInfo": @{@"name": @"Menlo-Regular", @"size": @19},
                             @"extensionTables": @NO, @"extensionIntraEmphasis": @YES,
                             @"htmlDetectFrontMatter": @NO};
                }];
            [self waitForExpectations:@[readEntered] timeout:2];
            XCTAssertEqualObjects(preferences.htmlStyleName, @"GitHub2");
            XCTAssertEqualObjects(preferences.editorBaseFontName, @"Menlo-Regular");
            XCTAssertNotNil(preferences.editorBaseFont);
            XCTAssertNil([startupDefaults persistentDomainForName:startupDomain][@"htmlStyleName"]);
            XCTAssertNil([startupDefaults persistentDomainForName:startupDomain][@"editorBaseFontInfo"]);
            XCTAssertFalse([startupDefaults boolForKey:@"MPDidMigrateFromLegacyBundleIdentifier"]);
            preferences.editorStyleName = @"explicit choice during migration";
            if (chooseDuringRead.boolValue) {
                preferences.documentZoomLevel = 1.5;
                preferences.htmlTaskList = NO;
                preferences.editorAutoSave = NO;
                [startupDefaults setBool:YES forKey:@"editorAutomaticDashSubstitutionEnabled"];
            }
            dispatch_semaphore_signal(release);
            NSPredicate *done = [NSPredicate predicateWithBlock:^BOOL(id object, NSDictionary *bindings) {
                return [startupDefaults boolForKey:@"MPDidMigrateFromLegacyBundleIdentifier"];
            }];
            XCTNSPredicateExpectation *completed = [[XCTNSPredicateExpectation alloc]
                initWithPredicate:done object:nil];
            [self waitForExpectations:@[completed] timeout:3];
            XCTAssertEqualObjects(preferences.htmlStyleName, @"legacy preview");
            XCTAssertEqualObjects(preferences.editorStyleName, @"explicit choice during migration");
            XCTAssertEqual(preferences.editorBaseFontSize, 19.0);
            XCTAssertFalse(preferences.extensionTables);
            XCTAssertEqual(preferences.documentZoomLevel, 1.5);
            XCTAssertFalse(preferences.htmlTaskList);
            XCTAssertFalse(preferences.editorAutoSave);
            XCTAssertTrue([startupDefaults boolForKey:@"editorAutomaticDashSubstitutionEnabled"]);
            // Historical migrations still apply to imported settings, while their
            // bookkeeping advances even when explicit current choices are protected.
            XCTAssertFalse(preferences.extensionIntraEmphasis);
            XCTAssertTrue(preferences.htmlDetectFrontMatter);
            XCTAssertEqual([startupDefaults integerForKey:@"MPMigrationVersion"], 6);
            XCTAssertTrue([startupDefaults boolForKey:@"MPDidApplyTaskListDefaultFix"]);
        } @finally {
            dispatch_semaphore_signal(release);
            [startupDefaults removePersistentDomainForName:startupDomain];
            [startupDefaults setVolatileDomain:registration forName:NSRegistrationDomain];
        }
    }
}

- (void)testNoThemeChoicesSurvivePendingMigrationCompletionAndNextLaunch
{
    for (NSNumber *choiceTime in @[@1, @2]) {
        NSString *domain = [@"migration.no-theme." stringByAppendingString:NSUUID.UUID.UUIDString];
        NSUserDefaults *defaults = [[NSUserDefaults alloc] initWithSuiteName:domain];
        NSDictionary *registration = [defaults volatileDomainForName:NSRegistrationDomain];
        dispatch_semaphore_t release = dispatch_semaphore_create(0);
        XCTestExpectation *entered = [self expectationWithDescription:@"Read waits for theme choice"];
        @try {
            MPPreferences *preferences = [[MPPreferences alloc] initWithDefaults:defaults domain:domain
                legacyReader:^NSDictionary *{
                    [entered fulfill];
                    dispatch_semaphore_wait(release, DISPATCH_TIME_FOREVER);
                    return @{@"editorStyleName": @"legacy editor", @"htmlStyleName": @"legacy preview", @"MPMigrationVersion": @6};
                }];
            [self waitForExpectations:@[entered] timeout:2];
            [defaults registerDefaults:@{@"otherComponentRegistration": @"preserve me"}];
            if (choiceTime.integerValue == 1) {
                preferences.editorStyleName = nil;
                preferences.htmlStyleName = nil;
                XCTAssertNil(preferences.editorStyleName);
                XCTAssertNil(preferences.htmlStyleName);
            }
            dispatch_semaphore_signal(release);
            XCTNSPredicateExpectation *finished = [[XCTNSPredicateExpectation alloc]
                initWithPredicate:[NSPredicate predicateWithBlock:^BOOL(id object, NSDictionary *bindings) {
                    return [defaults boolForKey:@"MPDidMigrateFromLegacyBundleIdentifier"];
                }] object:nil];
            [self waitForExpectations:@[finished] timeout:3];
            if (choiceTime.integerValue == 2) {
                XCTAssertEqualObjects(preferences.editorStyleName, @"legacy editor");
                XCTAssertEqualObjects(preferences.htmlStyleName, @"legacy preview");
                preferences.editorStyleName = nil;
                preferences.htmlStyleName = nil;
            }
            XCTAssertNil(preferences.editorStyleName);
            XCTAssertNil(preferences.htmlStyleName);
            XCTAssertEqualObjects([defaults objectForKey:@"otherComponentRegistration"], @"preserve me");
            NSDictionary *persisted = [defaults persistentDomainForName:domain];
            XCTAssertEqualObjects(persisted[@"editorMaximumWidth"], @1000.0);
            XCTAssertEqualObjects(persisted[@"editorAutoSave"], @YES);
            XCTAssertNil(persisted[@"MPPendingLegacyPreferenceClears"]);
            XCTestExpectation *retried = [self expectationWithDescription:@"Completed migration must not be retried"];
            retried.inverted = YES;
            MPPreferences *nextLaunch = [[MPPreferences alloc] initWithDefaults:defaults domain:domain
                legacyReader:^NSDictionary *{ [retried fulfill]; return nil; }];
            [self waitForExpectations:@[retried] timeout:0.5];
            XCTAssertNil(nextLaunch.editorStyleName);
            XCTAssertNil(nextLaunch.htmlStyleName);
            XCTAssertTrue(nextLaunch.editorAutoSave);
        } @finally {
            dispatch_semaphore_signal(release);
            [defaults removePersistentDomainForName:domain];
            [defaults setVolatileDomain:registration forName:NSRegistrationDomain];
        }
    }
}

- (void)testFailedReadCompletesMigrationAndFinishesLoading
{
    NSString *domain = [@"migration.failed-read." stringByAppendingString:NSUUID.UUID.UUIDString];
    NSUserDefaults *defaults = [[NSUserDefaults alloc] initWithSuiteName:domain];
    NSDictionary *registration = [defaults volatileDomainForName:NSRegistrationDomain];
    dispatch_semaphore_t release = dispatch_semaphore_create(0);
    XCTestExpectation *entered = [self expectationWithDescription:@"Read remains pending"];
    @try {
        MPPreferences *preferences = [[MPPreferences alloc] initWithDefaults:defaults domain:domain
            legacyReader:^NSDictionary *{
                [entered fulfill];
                dispatch_semaphore_wait(release, DISPATCH_TIME_FOREVER);
                return nil;
            }];
        [self waitForExpectations:@[entered] timeout:2];
        preferences.editorStyleName = nil;
        preferences.htmlStyleName = nil;
        dispatch_semaphore_signal(release);
        XCTNSPredicateExpectation *completed = [[XCTNSPredicateExpectation alloc]
            initWithPredicate:[NSPredicate predicateWithBlock:^BOOL(id object, NSDictionary *bindings) {
                return [defaults boolForKey:@"MPDidMigrateFromLegacyBundleIdentifier"];
            }] object:nil];
        [self waitForExpectations:@[completed] timeout:3];
        NSDictionary *persisted = [defaults persistentDomainForName:domain];
        XCTAssertNotNil(persisted[@"firstVersionInstalled"]);
        XCTAssertEqualObjects(persisted[@"editorAutoSave"], @YES);
        XCTAssertEqualObjects(persisted[@"editorMaximumWidth"], @1000.0);
        XCTAssertEqualObjects(persisted[@"MPMigrationVersion"], @6);
        XCTAssertNil(persisted[@"MPPendingLegacyPreferenceClears"]);
        XCTAssertNil(preferences.editorStyleName);
        XCTAssertNil(preferences.htmlStyleName);
        // Simulate a process restart: registration values are not persisted.
        [defaults setVolatileDomain:registration forName:NSRegistrationDomain];
        XCTestExpectation *retried = [self expectationWithDescription:@"Failed migration must not be retried"];
        retried.inverted = YES;
        MPPreferences *nextLaunch = [[MPPreferences alloc] initWithDefaults:defaults domain:domain
            legacyReader:^NSDictionary *{ [retried fulfill]; return nil; }];
        [self waitForExpectations:@[retried] timeout:0.5];
        XCTAssertNil(nextLaunch.editorStyleName);
        XCTAssertNil(nextLaunch.htmlStyleName);
    } @finally {
        dispatch_semaphore_signal(release);
        [defaults removePersistentDomainForName:domain];
        [defaults setVolatileDomain:registration forName:NSRegistrationDomain];
    }
}

- (void)testThemeClearsFromAnInterruptedLaunchSurviveTheNextLaunch
{
    NSString *domain = [@"migration.interrupted." stringByAppendingString:NSUUID.UUID.UUIDString];
    NSUserDefaults *defaults = [[NSUserDefaults alloc] initWithSuiteName:domain];
    NSDictionary *registration = [defaults volatileDomainForName:NSRegistrationDomain];
    dispatch_semaphore_t release = dispatch_semaphore_create(0);
    XCTestExpectation *entered = [self expectationWithDescription:@"Read remains pending"];
    @try {
        // State left by a launch that quit while its read was pending,
        // after the user chose no themes.
        [defaults setObject:@[@"editorStyleName", @"htmlStyleName"]
                     forKey:@"MPPendingLegacyPreferenceClears"];
        MPPreferences *preferences = [[MPPreferences alloc] initWithDefaults:defaults domain:domain
            legacyReader:^NSDictionary *{
                [entered fulfill];
                dispatch_semaphore_wait(release, DISPATCH_TIME_FOREVER);
                return @{@"editorStyleName": @"legacy editor", @"htmlStyleName": @"legacy preview"};
            }];
        [self waitForExpectations:@[entered] timeout:2];
        XCTAssertNil(preferences.editorStyleName);
        XCTAssertNil(preferences.htmlStyleName);
        dispatch_semaphore_signal(release);
        XCTNSPredicateExpectation *completed = [[XCTNSPredicateExpectation alloc]
            initWithPredicate:[NSPredicate predicateWithBlock:^BOOL(id object, NSDictionary *bindings) {
                return [defaults boolForKey:@"MPDidMigrateFromLegacyBundleIdentifier"];
            }] object:nil];
        [self waitForExpectations:@[completed] timeout:3];
        XCTAssertNil(preferences.editorStyleName);
        XCTAssertNil(preferences.htmlStyleName);
        XCTAssertNil([defaults objectForKey:@"MPPendingLegacyPreferenceClears"]);
    } @finally {
        dispatch_semaphore_signal(release);
        [defaults removePersistentDomainForName:domain];
        [defaults setVolatileDomain:registration forName:NSRegistrationDomain];
    }
}

- (void)testProductionInitializerPairsStandardDefaultsWithTheRunningBundleDomain
{
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    NSString *domain = NSBundle.mainBundle.bundleIdentifier;
    NSDictionary *original = [defaults persistentDomainForName:domain];
    @try {
        [defaults setPersistentDomain:@{@"htmlStyleName": @"explicit running-app theme",
            @"MPDidMigrateFromLegacyBundleIdentifier": @YES, @"MPMigrationVersion": @6}
            forName:domain];
        MPPreferences *preferences = [MPPreferences new];
        XCTAssertEqualObjects(preferences.preferencesDomainName, domain);
        XCTAssertEqualObjects(preferences.userDefaults, defaults);
        XCTAssertEqualObjects(preferences.htmlStyleName, @"explicit running-app theme");
        XCTAssertNotNil(preferences.firstVersionInstalled);
    } @finally {
        if (original) [defaults setPersistentDomain:original forName:domain];
        else [defaults removePersistentDomainForName:domain];
    }
}

@end
