//
//  MPUtilityTests.m
//  MacDown 3000
//
//  Created by Tzu-ping Chung  on 23/8.
//  Copyright (c) 2014 Tzu-ping Chung . All rights reserved.
//

#import <XCTest/XCTest.h>
#import "MPUtilities.h"
#import "MPEditorView.h"
#import "NSTextView+Autocomplete.h"
#import "NSDocumentController+Document.h"
#import "YAMLSerialization.h"
#import "NSString+Lookup.h"

@interface MPAuditOutputStream : NSOutputStream
@property (strong) NSOutputStream *backingStream;
@property BOOL didClose;
@end
@implementation MPAuditOutputStream
- (void)open { [self.backingStream open]; }
- (void)close { self.didClose = YES; [self.backingStream close]; }
- (NSInteger)write:(const uint8_t *)buffer maxLength:(NSUInteger)length {
    return [self.backingStream write:buffer maxLength:length];
}
@end

#import "FileURLInlining.h"
#import "NSPasteboard+Types.h"

@interface MPMutationDelegate : NSObject <NSTextViewDelegate>
@property (strong) NSUndoManager *manager;
@property BOOL refusesChange;
@end
@implementation MPMutationDelegate
- (NSUndoManager *)undoManagerForTextView:(NSTextView *)view { return self.manager; }
- (BOOL)textView:(NSTextView *)view shouldChangeTextInRange:(NSRange)range replacementString:(NSString *)string
{ return !self.refusesChange; }
@end

@interface MPUtilityTests : XCTestCase
@property (strong) NSString *tempDir;
@end


@implementation MPUtilityTests

- (void)setUp
{
    [super setUp];
    self.tempDir = [NSTemporaryDirectory()
        stringByAppendingPathComponent:[[NSUUID UUID] UUIDString]];
    [[NSFileManager defaultManager] createDirectoryAtPath:self.tempDir
                              withIntermediateDirectories:YES
                                               attributes:nil
                                                    error:nil];
}

- (void)tearDown
{
    [[NSFileManager defaultManager] removeItemAtPath:self.tempDir error:nil];
    [super tearDown];
}

#pragma mark - Existing Tests

- (void)testGetObjectFromJavaScript
{
    NSString *code = (
        @"var obj = { foo: 'bar', baz: 42 };"
        @"var arr = [0, null, {}];"
    );
    id obj = MPGetObjectFromJavaScript(code, @"obj");
    id objx = @{@"foo": @"bar", @"baz": @42};
    XCTAssertEqualObjects(obj, objx, @"JavaScript object to NSDictionary");

    id arr = MPGetObjectFromJavaScript(code, @"arr");
    id arrx = @[@0, [NSNull null], @{}];
    XCTAssertEqualObjects(arr, arrx, @"JavaScript object to NSDictionary");
}

#pragma mark - MPHighlightingThemeURLForNameInPaths Tests

- (void)testHighlightingThemeURLReturnsUserThemeWhenPresent
{
    // Create a user theme directory with a custom theme file
    NSString *userThemeDir = [self.tempDir
        stringByAppendingPathComponent:@"Prism/themes"];
    [[NSFileManager defaultManager] createDirectoryAtPath:userThemeDir
                              withIntermediateDirectories:YES
                                               attributes:nil
                                                    error:nil];
    NSString *themeFile = [userThemeDir
        stringByAppendingPathComponent:@"prism-custom.css"];
    [@"/* custom theme */" writeToFile:themeFile
                            atomically:YES
                              encoding:NSUTF8StringEncoding
                                 error:nil];

    NSURL *result = MPHighlightingThemeURLForNameInPaths(@"Custom",
                                                         self.tempDir,
                                                         nil);
    XCTAssertNotNil(result, @"Should find user-provided theme");
    XCTAssertTrue([result.path hasSuffix:@"prism-custom.css"],
                  @"Should return user theme path, got: %@", result.path);
}

- (void)testHighlightingThemeURLPreservesUserThemeFilenameCase
{
    NSString *userThemeDir = [self.tempDir
        stringByAppendingPathComponent:@"Prism/themes"];
    [[NSFileManager defaultManager] createDirectoryAtPath:userThemeDir
                              withIntermediateDirectories:YES
                                               attributes:nil
                                                    error:nil];
    [@"/* custom theme */" writeToFile:[userThemeDir
        stringByAppendingPathComponent:@"prism-Embark6.css"]
                            atomically:YES
                              encoding:NSUTF8StringEncoding
                                 error:nil];

    NSURL *result = MPHighlightingThemeURLForNameInPaths(@"Embark6",
                                                         self.tempDir,
                                                         nil);
    XCTAssertNotNil(result, @"Should find mixed-case user theme");
    XCTAssertEqualObjects(result.lastPathComponent, @"prism-Embark6.css",
                          @"Should return the actual theme filename");
}

- (void)testHighlightingThemeURLReturnsBundleURLWhenNoUserTheme
{
    // Create a fake bundle theme directory
    NSString *bundleThemeDir = [self.tempDir
        stringByAppendingPathComponent:@"bundle/Prism/themes"];
    [[NSFileManager defaultManager] createDirectoryAtPath:bundleThemeDir
                              withIntermediateDirectories:YES
                                               attributes:nil
                                                    error:nil];
    NSString *bundleThemeFile = [bundleThemeDir
        stringByAppendingPathComponent:@"prism-tomorrow.css"];
    [@"/* bundle tomorrow */" writeToFile:bundleThemeFile
                               atomically:YES
                                 encoding:NSUTF8StringEncoding
                                    error:nil];

    NSString *emptyUserDir = [self.tempDir
        stringByAppendingPathComponent:@"user"];
    [[NSFileManager defaultManager] createDirectoryAtPath:emptyUserDir
                              withIntermediateDirectories:YES
                                               attributes:nil
                                                    error:nil];

    NSString *bundleRoot = [self.tempDir
        stringByAppendingPathComponent:@"bundle"];

    NSURL *result = MPHighlightingThemeURLForNameInPaths(@"Tomorrow",
                                                         emptyUserDir,
                                                         bundleRoot);
    XCTAssertNotNil(result, @"Should fall back to bundle theme");
    XCTAssertTrue([result.path hasSuffix:@"prism-tomorrow.css"],
                  @"Should return bundle theme path, got: %@", result.path);
}

- (void)testHighlightingThemeURLUserOverridesBundleTheme
{
    // Both user and bundle have the same theme name; user should win
    NSString *bundleRoot = [self.tempDir
        stringByAppendingPathComponent:@"bundle"];
    NSString *bundleThemeDir = [bundleRoot
        stringByAppendingPathComponent:@"Prism/themes"];
    [[NSFileManager defaultManager] createDirectoryAtPath:bundleThemeDir
                              withIntermediateDirectories:YES
                                               attributes:nil
                                                    error:nil];
    [@"/* bundle version */" writeToFile:[bundleThemeDir
        stringByAppendingPathComponent:@"prism-okaidia.css"]
                              atomically:YES
                                encoding:NSUTF8StringEncoding
                                   error:nil];

    NSString *userRoot = [self.tempDir
        stringByAppendingPathComponent:@"user"];
    NSString *userThemeDir = [userRoot
        stringByAppendingPathComponent:@"Prism/themes"];
    [[NSFileManager defaultManager] createDirectoryAtPath:userThemeDir
                              withIntermediateDirectories:YES
                                               attributes:nil
                                                    error:nil];
    [@"/* user version */" writeToFile:[userThemeDir
        stringByAppendingPathComponent:@"prism-okaidia.css"]
                              atomically:YES
                                encoding:NSUTF8StringEncoding
                                   error:nil];

    NSURL *result = MPHighlightingThemeURLForNameInPaths(@"Okaidia",
                                                         userRoot,
                                                         bundleRoot);
    XCTAssertNotNil(result, @"Should find theme");
    XCTAssertTrue([result.path containsString:@"user/"],
                  @"User theme should override bundle, got: %@", result.path);
}

- (void)testHighlightingThemeURLFallsBackToDefaultTheme
{
    // Non-existent theme name; should fall back to prism.css (default)
    NSString *bundleRoot = [self.tempDir
        stringByAppendingPathComponent:@"bundle"];
    NSString *bundleThemeDir = [bundleRoot
        stringByAppendingPathComponent:@"Prism/themes"];
    [[NSFileManager defaultManager] createDirectoryAtPath:bundleThemeDir
                              withIntermediateDirectories:YES
                                               attributes:nil
                                                    error:nil];
    [@"/* default */" writeToFile:[bundleThemeDir
        stringByAppendingPathComponent:@"prism.css"]
                        atomically:YES
                          encoding:NSUTF8StringEncoding
                             error:nil];

    NSString *userRoot = [self.tempDir
        stringByAppendingPathComponent:@"user"];
    [[NSFileManager defaultManager] createDirectoryAtPath:userRoot
                              withIntermediateDirectories:YES
                                               attributes:nil
                                                    error:nil];

    NSURL *result = MPHighlightingThemeURLForNameInPaths(@"Nonexistent",
                                                         userRoot,
                                                         bundleRoot);
    XCTAssertNotNil(result, @"Should fall back to default theme");
    XCTAssertTrue([result.path hasSuffix:@"prism.css"],
                  @"Should return default prism.css, got: %@", result.path);
}

- (void)testHighlightingThemeURLHandlesCSSExtensionInName
{
    // Name already includes .css extension — should still work
    NSString *userRoot = [self.tempDir
        stringByAppendingPathComponent:@"user"];
    NSString *userThemeDir = [userRoot
        stringByAppendingPathComponent:@"Prism/themes"];
    [[NSFileManager defaultManager] createDirectoryAtPath:userThemeDir
                              withIntermediateDirectories:YES
                                               attributes:nil
                                                    error:nil];
    [@"/* theme */" writeToFile:[userThemeDir
        stringByAppendingPathComponent:@"prism-solarized.css"]
                     atomically:YES
                       encoding:NSUTF8StringEncoding
                          error:nil];

    NSURL *result = MPHighlightingThemeURLForNameInPaths(@"solarized.css",
                                                         userRoot,
                                                         nil);
    XCTAssertNotNil(result, @"Should handle .css in name");
    XCTAssertTrue([result.path hasSuffix:@"prism-solarized.css"],
                  @"Should strip extra .css, got: %@", result.path);
}

#pragma mark - MPListHighlightingThemes Tests

- (void)testListHighlightingThemesReturnsBundledThemes
{
    NSString *bundleRoot = [self.tempDir
        stringByAppendingPathComponent:@"bundle"];
    NSString *bundleThemeDir = [bundleRoot
        stringByAppendingPathComponent:@"Prism/themes"];
    [[NSFileManager defaultManager] createDirectoryAtPath:bundleThemeDir
                              withIntermediateDirectories:YES
                                               attributes:nil
                                                    error:nil];
    // Create bundled theme files
    for (NSString *name in @[@"prism.css", @"prism-okaidia.css",
                             @"prism-tomorrow.css"])
    {
        [@"/* theme */" writeToFile:[bundleThemeDir
            stringByAppendingPathComponent:name]
                         atomically:YES
                           encoding:NSUTF8StringEncoding
                              error:nil];
    }

    NSString *emptyUserDir = [self.tempDir
        stringByAppendingPathComponent:@"user"];
    [[NSFileManager defaultManager] createDirectoryAtPath:emptyUserDir
                              withIntermediateDirectories:YES
                                               attributes:nil
                                                    error:nil];

    NSArray *themes = MPListHighlightingThemesInPaths(emptyUserDir,
                                                       bundleRoot);
    XCTAssertTrue(themes.count >= 2,
                  @"Should include bundled themes, got %lu",
                  (unsigned long)themes.count);
    XCTAssertTrue([themes containsObject:@"Okaidia"],
                  @"Should include Okaidia");
    XCTAssertTrue([themes containsObject:@"Tomorrow"],
                  @"Should include Tomorrow");
    // prism.css (default) should NOT appear in the list — it's shown
    // separately as "(Default)"
    XCTAssertFalse([themes containsObject:@""],
                   @"Default theme should not produce empty name");
}

- (void)testListHighlightingThemesIncludesUserThemes
{
    NSString *bundleRoot = [self.tempDir
        stringByAppendingPathComponent:@"bundle"];
    NSString *bundleThemeDir = [bundleRoot
        stringByAppendingPathComponent:@"Prism/themes"];
    [[NSFileManager defaultManager] createDirectoryAtPath:bundleThemeDir
                              withIntermediateDirectories:YES
                                               attributes:nil
                                                    error:nil];
    [@"/* theme */" writeToFile:[bundleThemeDir
        stringByAppendingPathComponent:@"prism-okaidia.css"]
                     atomically:YES
                       encoding:NSUTF8StringEncoding
                          error:nil];

    NSString *userRoot = [self.tempDir
        stringByAppendingPathComponent:@"user"];
    NSString *userThemeDir = [userRoot
        stringByAppendingPathComponent:@"Prism/themes"];
    [[NSFileManager defaultManager] createDirectoryAtPath:userThemeDir
                              withIntermediateDirectories:YES
                                               attributes:nil
                                                    error:nil];
    [@"/* custom */" writeToFile:[userThemeDir
        stringByAppendingPathComponent:@"prism-mytheme.css"]
                      atomically:YES
                        encoding:NSUTF8StringEncoding
                           error:nil];

    NSArray *themes = MPListHighlightingThemesInPaths(userRoot, bundleRoot);
    XCTAssertTrue([themes containsObject:@"Okaidia"],
                  @"Should include bundled theme");
    XCTAssertTrue([themes containsObject:@"Mytheme"],
                  @"Should include user theme");
}

- (void)testListHighlightingThemesDeduplicatesOnConflict
{
    // Same theme name in both user and bundle — should appear only once
    NSString *bundleRoot = [self.tempDir
        stringByAppendingPathComponent:@"bundle"];
    NSString *bundleThemeDir = [bundleRoot
        stringByAppendingPathComponent:@"Prism/themes"];
    [[NSFileManager defaultManager] createDirectoryAtPath:bundleThemeDir
                              withIntermediateDirectories:YES
                                               attributes:nil
                                                    error:nil];
    [@"/* bundle */" writeToFile:[bundleThemeDir
        stringByAppendingPathComponent:@"prism-okaidia.css"]
                      atomically:YES
                        encoding:NSUTF8StringEncoding
                           error:nil];

    NSString *userRoot = [self.tempDir
        stringByAppendingPathComponent:@"user"];
    NSString *userThemeDir = [userRoot
        stringByAppendingPathComponent:@"Prism/themes"];
    [[NSFileManager defaultManager] createDirectoryAtPath:userThemeDir
                              withIntermediateDirectories:YES
                                               attributes:nil
                                                    error:nil];
    [@"/* user */" writeToFile:[userThemeDir
        stringByAppendingPathComponent:@"prism-okaidia.css"]
                    atomically:YES
                      encoding:NSUTF8StringEncoding
                         error:nil];

    NSArray *themes = MPListHighlightingThemesInPaths(userRoot, bundleRoot);
    NSUInteger count = 0;
    for (NSString *name in themes) {
        if ([name isEqualToString:@"Okaidia"])
            count++;
    }
    XCTAssertEqual(count, 1UL,
                   @"Theme name should appear only once, got %lu",
                   (unsigned long)count);
}

- (void)testListHighlightingThemesIgnoresNonCSSFiles
{
    NSString *bundleRoot = [self.tempDir
        stringByAppendingPathComponent:@"bundle"];
    NSString *bundleThemeDir = [bundleRoot
        stringByAppendingPathComponent:@"Prism/themes"];
    [[NSFileManager defaultManager] createDirectoryAtPath:bundleThemeDir
                              withIntermediateDirectories:YES
                                               attributes:nil
                                                    error:nil];
    [@"/* theme */" writeToFile:[bundleThemeDir
        stringByAppendingPathComponent:@"prism-okaidia.css"]
                     atomically:YES
                       encoding:NSUTF8StringEncoding
                          error:nil];
    [@"not a theme" writeToFile:[bundleThemeDir
        stringByAppendingPathComponent:@"README.md"]
                     atomically:YES
                       encoding:NSUTF8StringEncoding
                          error:nil];

    NSString *emptyUserDir = [self.tempDir
        stringByAppendingPathComponent:@"user"];
    [[NSFileManager defaultManager] createDirectoryAtPath:emptyUserDir
                              withIntermediateDirectories:YES
                                               attributes:nil
                                                    error:nil];

    NSArray *themes = MPListHighlightingThemesInPaths(emptyUserDir,
                                                       bundleRoot);
    XCTAssertEqual(themes.count, 1UL,
                   @"Should only include CSS files, got %lu",
                   (unsigned long)themes.count);
    XCTAssertTrue([themes containsObject:@"Okaidia"]);
}

- (void)testListHighlightingThemesReturnsEmptyWhenNoThemes
{
    NSString *emptyUserDir = [self.tempDir
        stringByAppendingPathComponent:@"user"];
    NSString *emptyBundleDir = [self.tempDir
        stringByAppendingPathComponent:@"bundle"];
    [[NSFileManager defaultManager] createDirectoryAtPath:emptyUserDir
                              withIntermediateDirectories:YES
                                               attributes:nil
                                                    error:nil];
    [[NSFileManager defaultManager] createDirectoryAtPath:emptyBundleDir
                              withIntermediateDirectories:YES
                                               attributes:nil
                                                    error:nil];

    NSArray *themes = MPListHighlightingThemesInPaths(emptyUserDir,
                                                       emptyBundleDir);
    XCTAssertNotNil(themes, @"Should return non-nil array");
    XCTAssertEqual(themes.count, 0UL,
                   @"Should be empty when no themes exist");
}

#pragma mark - MPDataFilePathForNameInPaths Tests (styles)

- (void)testStylePathForNameResolvesUserBundleAndCSSExtension
{
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *userDir = [self.tempDir stringByAppendingPathComponent:@"user/Styles"];
    NSString *bundleDir = [self.tempDir stringByAppendingPathComponent:@"bundle/Styles"];
    [fm createDirectoryAtPath:userDir withIntermediateDirectories:YES attributes:nil error:nil];
    [fm createDirectoryAtPath:bundleDir withIntermediateDirectories:YES attributes:nil error:nil];
    NSString *userRoot = [self.tempDir stringByAppendingPathComponent:@"user"];
    NSString *bundleRoot = [self.tempDir stringByAppendingPathComponent:@"bundle"];

    // User style shadows a same-named bundle style.
    NSString *userShared = [userDir stringByAppendingPathComponent:@"GitHub.css"];
    NSString *bundleShared = [bundleDir stringByAppendingPathComponent:@"GitHub.css"];
    [@"/* user */" writeToFile:userShared atomically:YES encoding:NSUTF8StringEncoding error:nil];
    [@"/* bundle */" writeToFile:bundleShared atomically:YES encoding:NSUTF8StringEncoding error:nil];
    XCTAssertEqualObjects(MPDataFilePathForNameInPaths(@"GitHub", kMPStylesDirectoryName, kMPStyleFileExtension, userRoot, bundleRoot),
                          userShared, @"User style should shadow same-named bundle style");

    // Bundle style is used as a fallback when absent from the user root.
    NSString *bundleOnly = [bundleDir stringByAppendingPathComponent:@"BundleOnly.css"];
    [@"/* bundle only */" writeToFile:bundleOnly atomically:YES encoding:NSUTF8StringEncoding error:nil];
    XCTAssertEqualObjects(MPDataFilePathForNameInPaths(@"BundleOnly", kMPStylesDirectoryName, kMPStyleFileExtension, userRoot, bundleRoot),
                          bundleOnly, @"Should fall back to bundle when absent from user root");

    // A name without an extension gets ".css" appended.
    NSString *result = MPDataFilePathForNameInPaths(@"GitHub", kMPStylesDirectoryName, kMPStyleFileExtension, userRoot, bundleRoot);
    XCTAssertTrue([result hasSuffix:@".css"],
                  @"Should append the .css extension, got: %@", result);
}

- (void)testStylePathForNameHandlesNilAndMissingNames
{
    NSString *userRoot = [self.tempDir stringByAppendingPathComponent:@"user"];
    NSString *bundleRoot = [self.tempDir stringByAppendingPathComponent:@"bundle"];
    [[NSFileManager defaultManager] createDirectoryAtPath:userRoot
        withIntermediateDirectories:YES attributes:nil error:nil];
    [[NSFileManager defaultManager] createDirectoryAtPath:bundleRoot
        withIntermediateDirectories:YES attributes:nil error:nil];

    XCTAssertNil(MPDataFilePathForNameInPaths(nil, kMPStylesDirectoryName, kMPStyleFileExtension, userRoot, bundleRoot),
                @"A nil name should produce a nil result");

    NSString *result = MPDataFilePathForNameInPaths(@"Nonexistent", kMPStylesDirectoryName, kMPStyleFileExtension, userRoot, bundleRoot);
    NSString *expected = [NSString pathWithComponents:@[
        userRoot, kMPStylesDirectoryName, @"Nonexistent.css"]];
    XCTAssertEqualObjects(result, expected,
                          @"Should fall through to the (nonexistent) user path "
                          @"when absent from both roots");
}

#pragma mark - MPListDataFilesInPaths Tests (styles)

- (void)testListStylesheetsUnionsDedupsAndFiltersByExtension
{
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *bundleDir = [self.tempDir stringByAppendingPathComponent:@"bundle/Styles"];
    NSString *userDir = [self.tempDir stringByAppendingPathComponent:@"user/Styles"];
    [fm createDirectoryAtPath:bundleDir withIntermediateDirectories:YES attributes:nil error:nil];
    [fm createDirectoryAtPath:userDir withIntermediateDirectories:YES attributes:nil error:nil];

    // GitHub.css in both roots (dedup), Solarized.css only in bundle
    // (extension stripped), MyStyle.css only in user (union), and a
    // non-.css file that must be ignored.
    for (NSString *name in @[@"GitHub.css", @"Solarized.css"])
        [@"/* bundle */" writeToFile:[bundleDir stringByAppendingPathComponent:name]
                           atomically:YES encoding:NSUTF8StringEncoding error:nil];
    [@"not a stylesheet" writeToFile:[bundleDir stringByAppendingPathComponent:@"README.md"]
                           atomically:YES encoding:NSUTF8StringEncoding error:nil];
    for (NSString *name in @[@"GitHub.css", @"MyStyle.css"])
        [@"/* user */" writeToFile:[userDir stringByAppendingPathComponent:name]
                         atomically:YES encoding:NSUTF8StringEncoding error:nil];

    NSString *userRoot = [self.tempDir stringByAppendingPathComponent:@"user"];
    NSString *bundleRoot = [self.tempDir stringByAppendingPathComponent:@"bundle"];

    NSArray *result = MPListDataFilesInPaths(kMPStylesDirectoryName, kMPStyleFileExtension, userRoot, bundleRoot);
    XCTAssertEqualObjects(result, (@[@"GitHub", @"MyStyle", @"Solarized"]),
        @"Should union distinct names, dedup names present in both roots, "
        @"strip .css, and ignore non-.css files, got: %@", result);
}

- (void)testListStylesheetsSortsAndTreatsEmptyOrNilInputsAsEmpty
{
    NSString *bundleDir = [self.tempDir stringByAppendingPathComponent:@"bundle/Styles"];
    [[NSFileManager defaultManager] createDirectoryAtPath:bundleDir
        withIntermediateDirectories:YES attributes:nil error:nil];
    for (NSString *name in @[@"Zebra.css", @"Apple.css", @"Mango10.css", @"Mango2.css"])
        [@"/* theme */" writeToFile:[bundleDir stringByAppendingPathComponent:name]
                         atomically:YES encoding:NSUTF8StringEncoding error:nil];
    NSString *bundleRoot = [self.tempDir stringByAppendingPathComponent:@"bundle"];

    NSArray *result = MPListDataFilesInPaths(kMPStylesDirectoryName, kMPStyleFileExtension, nil, bundleRoot);
    NSArray *expected = [result sortedArrayUsingComparator:
        ^NSComparisonResult(NSString *a, NSString *b) {
            return [a localizedStandardCompare:b];
        }];
    XCTAssertEqualObjects(result, expected,
                          @"Result should be sorted via localizedStandardCompare: "
                          @"(e.g. Mango2 before Mango10)");

    XCTAssertEqualObjects(MPListDataFilesInPaths(kMPStylesDirectoryName, kMPStyleFileExtension, nil, nil), @[],
                          @"Should return an empty array for nil roots");
}

#pragma mark - MPContentHashOfFileAtPath Tests

- (void)testContentHashOfFileAtPath
{
    // Expected value computed via:
    //   printf 'test\n' | shasum -a 256
    // => f2ca1bb6c7e907d06dafe4687e579fce76b37e4e93b7605022da52e6ccc26fd2
    NSString *knownFile = [self.tempDir stringByAppendingPathComponent:@"known.txt"];
    [@"test\n" writeToFile:knownFile atomically:YES encoding:NSUTF8StringEncoding error:nil];
    NSString *expectedHash =
        @"f2ca1bb6c7e907d06dafe4687e579fce76b37e4e93b7605022da52e6ccc26fd2";
    XCTAssertEqualObjects(MPContentHashOfFileAtPath(knownFile), expectedHash,
                          @"Hash of known content should match the precomputed SHA-256");

    NSString *missingFile = [self.tempDir stringByAppendingPathComponent:@"does-not-exist.css"];
    XCTAssertNil(MPContentHashOfFileAtPath(missingFile),
                @"Hashing a nonexistent path should return nil");
}

#pragma mark - MPPruneStockFilesInDirectory Tests

- (void)testPruneStockFilesDeletesFileMatchingNameAndHash
{
    NSString *stylesDir = [self.tempDir stringByAppendingPathComponent:@"Styles"];
    [[NSFileManager defaultManager] createDirectoryAtPath:stylesDir
        withIntermediateDirectories:YES attributes:nil error:nil];
    NSString *stockFile = [stylesDir stringByAppendingPathComponent:@"Stock.style"];
    [@"/* stock content */" writeToFile:stockFile atomically:YES
                              encoding:NSUTF8StringEncoding error:nil];
    NSDictionary *hashesByName = @{
        @"Stock.style": [NSSet setWithObject:MPContentHashOfFileAtPath(stockFile)],
    };

    NSUInteger deleted = MPPruneStockFilesInDirectory(stylesDir, hashesByName);
    XCTAssertEqual(deleted, 1UL, @"Should report one deleted file");
    XCTAssertFalse([[NSFileManager defaultManager] fileExistsAtPath:stockFile],
                   @"Matching stock file should be deleted");
}

- (void)testPruneStockFilesKeepsFileWhenContentDoesNotMatch
{
    NSString *stylesDir = [self.tempDir stringByAppendingPathComponent:@"Styles"];
    [[NSFileManager defaultManager] createDirectoryAtPath:stylesDir
        withIntermediateDirectories:YES attributes:nil error:nil];
    NSString *customFile = [stylesDir stringByAppendingPathComponent:@"Custom.css"];
    [@"/* custom, not stock */" writeToFile:customFile atomically:YES
                                    encoding:NSUTF8StringEncoding error:nil];
    // The dict has an entry for this filename, but not this content's hash.
    NSDictionary *hashesByName = @{
        @"Custom.css": [NSSet setWithObject:
            @"0000000000000000000000000000000000000000000000000000000000000000"],
    };

    NSUInteger deleted = MPPruneStockFilesInDirectory(stylesDir, hashesByName);
    XCTAssertEqual(deleted, 0UL,
                   @"A non-matching file should not be counted as deleted");
    XCTAssertTrue([[NSFileManager defaultManager] fileExistsAtPath:customFile],
                  @"Non-matching custom file should survive pruning");
}

- (void)testPruneStockFilesDoesNotDeleteHashMatchUnderDifferentFilename
{
    // Regression test for the bug this API shape fixes: a user file whose
    // content happens to be byte-identical to a historical stock style
    // must NOT be deleted if it is filed under a different filename.
    NSString *stylesDir = [self.tempDir stringByAppendingPathComponent:@"Styles"];
    [[NSFileManager defaultManager] createDirectoryAtPath:stylesDir
        withIntermediateDirectories:YES attributes:nil error:nil];
    NSString *userFile = [stylesDir stringByAppendingPathComponent:@"MyBackup.css"];
    [@"/* byte-identical to a stock style */" writeToFile:userFile atomically:YES
                                                  encoding:NSUTF8StringEncoding error:nil];
    // The matching hash is filed only under "GitHub.css", not the
    // "MyBackup.css" name this user file actually has on disk.
    NSDictionary *hashesByName = @{
        @"GitHub.css": [NSSet setWithObject:MPContentHashOfFileAtPath(userFile)],
    };

    NSUInteger deleted = MPPruneStockFilesInDirectory(stylesDir, hashesByName);
    XCTAssertEqual(deleted, 0UL,
                   @"A content-hash match under an unrelated filename must not "
                   @"cause deletion");
    XCTAssertTrue([[NSFileManager defaultManager] fileExistsAtPath:userFile],
                  @"User file should survive despite the hash collision under "
                  @"a different filename");
}

- (void)testPruneStockFilesOnAbsentDirectoryReturnsZero
{
    NSString *missingDir = [self.tempDir stringByAppendingPathComponent:@"NoSuchStyles"];
    NSDictionary *hashesByName = @{
        @"Stock.css": [NSSet setWithObject:
            @"1111111111111111111111111111111111111111111111111111111111111111"],
    };

    NSUInteger deleted = MPPruneStockFilesInDirectory(missingDir, hashesByName);
    XCTAssertEqual(deleted, 0UL,
                   @"An absent directory should report zero deletions");
}

#pragma mark - MPKnownStockStyleHashesByName Tests

- (void)testKnownStockStyleHashesByNameStructureAndFormat
{
    NSDictionary *hashesByName = MPKnownStockStyleHashesByName();
    NSPredicate *hexPredicate = [NSPredicate predicateWithFormat:
        @"SELF MATCHES %@", @"^[0-9a-f]{64}$"];

    NSUInteger total = 0;
    for (NSString *fileName in hashesByName)
    {
        XCTAssertTrue([fileName hasSuffix:@".css"],
                      @"Every key should be a .css filename, got: %@", fileName);
        NSSet *hashes = hashesByName[fileName];
        total += hashes.count;
        for (NSString *hash in hashes)
            XCTAssertTrue([hexPredicate evaluateWithObject:hash],
                          @"Hash should be 64 lowercase hex characters, got: %@", hash);
    }
    XCTAssertEqual(total, 48UL,
                   @"Expected 48 known stock stylesheet hashes across all "
                   @"filenames, got %lu", (unsigned long)total);
}

#pragma mark - Theme resolution, listing and stock table (#777)

- (void)writeText:(NSString *)text toThemeFile:(NSString *)name underRoot:(NSString *)root
{
    NSString *dir = [self.tempDir stringByAppendingPathComponent:
        [root stringByAppendingPathComponent:kMPThemesDirectoryName]];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir
        withIntermediateDirectories:YES attributes:nil error:nil];
    [text writeToFile:[dir stringByAppendingPathComponent:name] atomically:YES
             encoding:NSUTF8StringEncoding error:nil];
}

- (void)testDataFilePathFallsBackToBundleForThemes
{
    [self writeText:@"bundle" toThemeFile:@"BundleOnly.style" underRoot:@"bundle"];
    NSString *userRoot = [self.tempDir stringByAppendingPathComponent:@"user"];
    NSString *bundleRoot = [self.tempDir stringByAppendingPathComponent:@"bundle"];
    [[NSFileManager defaultManager] createDirectoryAtPath:userRoot
        withIntermediateDirectories:YES attributes:nil error:nil];

    NSString *expected = [NSString pathWithComponents:@[
        bundleRoot, kMPThemesDirectoryName, @"BundleOnly.style"]];
    XCTAssertEqualObjects(
        MPDataFilePathForNameInPaths(@"BundleOnly", kMPThemesDirectoryName,
                                     kMPThemeFileExtension, userRoot, bundleRoot),
        expected, @"A theme absent from the user Themes/ should resolve to the bundle");
}

- (void)testDataFilePathUserShadowsBundleForThemes
{
    [self writeText:@"user" toThemeFile:@"X.style" underRoot:@"user"];
    [self writeText:@"bundle" toThemeFile:@"X.style" underRoot:@"bundle"];
    NSString *userRoot = [self.tempDir stringByAppendingPathComponent:@"user"];
    NSString *bundleRoot = [self.tempDir stringByAppendingPathComponent:@"bundle"];

    NSString *expected = [NSString pathWithComponents:@[
        userRoot, kMPThemesDirectoryName, @"X.style"]];
    XCTAssertEqualObjects(
        MPDataFilePathForNameInPaths(@"X", kMPThemesDirectoryName,
                                     kMPThemeFileExtension, userRoot, bundleRoot),
        expected, @"A user theme should shadow the same-named bundle theme");
}

- (void)testListDataFilesUnionsUserAndBundleThemes
{
    for (NSString *n in @[@"Both.style", @"BundleOnly.style"])
        [self writeText:@"bundle" toThemeFile:n underRoot:@"bundle"];
    for (NSString *n in @[@"Both.style", @"MyTheme.style"])
        [self writeText:@"user" toThemeFile:n underRoot:@"user"];
    [self writeText:@"x" toThemeFile:@"COMMUNITY-THEMES-LICENSE.txt" underRoot:@"bundle"];
    NSString *userRoot = [self.tempDir stringByAppendingPathComponent:@"user"];
    NSString *bundleRoot = [self.tempDir stringByAppendingPathComponent:@"bundle"];

    NSArray *result = MPListDataFilesInPaths(kMPThemesDirectoryName,
                                             kMPThemeFileExtension, userRoot, bundleRoot);
    XCTAssertEqualObjects(result, (@[@"Both", @"BundleOnly", @"MyTheme"]),
        @"Should list the union once each, extension stripped, ignoring "
        @"non-.style files, got: %@", result);
}

- (void)testKnownStockThemeNamesAllExistInBundle
{
    NSDictionary *hashesByName = MPKnownStockThemeHashesByName();
    XCTAssertEqual(hashesByName.count, 36UL,
                   @"Expected 36 stock theme filenames, got %lu",
                   (unsigned long)hashesByName.count);
    NSString *bundleThemes = [[NSBundle mainBundle].resourcePath
        stringByAppendingPathComponent:kMPThemesDirectoryName];
    for (NSString *fileName in hashesByName)
        XCTAssertTrue([[NSFileManager defaultManager] fileExistsAtPath:
                          [bundleThemes stringByAppendingPathComponent:fileName]],
                      @"Pruned name %@ has no bundle fallback", fileName);
}

- (void)testKnownStockThemeHashesStructureAndFormat
{
    NSDictionary *hashesByName = MPKnownStockThemeHashesByName();
    NSPredicate *hexPredicate = [NSPredicate predicateWithFormat:
        @"SELF MATCHES %@", @"^[0-9a-f]{64}$"];
    NSUInteger total = 0;
    for (NSString *fileName in hashesByName)
    {
        NSSet *hashes = hashesByName[fileName];
        total += hashes.count;
        for (NSString *hash in hashes)
            XCTAssertTrue([hexPredicate evaluateWithObject:hash],
                          @"Hash should be 64 lowercase hex characters, got: %@", hash);
    }
    XCTAssertEqual(total, 51UL,
                   @"Expected 51 known stock theme hashes, got %lu", (unsigned long)total);
}

#pragma mark - MPListHighlightingThemesInPaths Tests

- (void)testListHighlightingThemesSortedAlphabetically
{
    NSString *bundleRoot = [self.tempDir
        stringByAppendingPathComponent:@"bundle"];
    NSString *bundleThemeDir = [bundleRoot
        stringByAppendingPathComponent:@"Prism/themes"];
    [[NSFileManager defaultManager] createDirectoryAtPath:bundleThemeDir
                              withIntermediateDirectories:YES
                                               attributes:nil
                                                    error:nil];
    for (NSString *name in @[@"prism-tomorrow.css", @"prism-atelierdune.css",
                             @"prism-okaidia.css"])
    {
        [@"/* theme */" writeToFile:[bundleThemeDir
            stringByAppendingPathComponent:name]
                         atomically:YES
                           encoding:NSUTF8StringEncoding
                              error:nil];
    }

    NSString *emptyUserDir = [self.tempDir
        stringByAppendingPathComponent:@"user"];
    [[NSFileManager defaultManager] createDirectoryAtPath:emptyUserDir
                              withIntermediateDirectories:YES
                                               attributes:nil
                                                    error:nil];

    NSArray *themes = MPListHighlightingThemesInPaths(emptyUserDir,
                                                       bundleRoot);
    NSArray *sorted = [themes sortedArrayUsingSelector:@selector(compare:)];
    XCTAssertEqualObjects(themes, sorted,
                          @"Themes should be sorted alphabetically");
}

- (void)testUnindentPreservesCursorInsideRemovedIndent {
    NSTextView *view = [[NSTextView alloc] initWithFrame:NSZeroRect];
    view.string = @"    content";
    view.selectedRange = NSMakeRange(0, 0);
    [view unindentSelectedLines];
    XCTAssertEqualObjects(view.string, @"content");
    XCTAssertTrue(NSEqualRanges(view.selectedRange, NSMakeRange(0, 0)));
}

- (void)testUnindentRemovesWhitespaceOnlyLineAndPreservesSelection {
    NSTextView *view = [[NSTextView alloc] initWithFrame:NSZeroRect];
    view.string = @"    \n    text";
    view.selectedRange = NSMakeRange(0, view.string.length);
    [view unindentSelectedLines];
    XCTAssertEqualObjects(view.string, @"\ntext");
    XCTAssertTrue(NSEqualRanges(view.selectedRange, NSMakeRange(0, view.string.length)));
}

- (void)testHeaderRemovalKeepsCursorInsideMarkerInBounds {
    NSTextView *view = [[NSTextView alloc] initWithFrame:NSZeroRect];
    view.string = @"### heading";
    view.selectedRange = NSMakeRange(0, 0);
    [view makeHeaderForSelectedLinesWithLevel:0];
    XCTAssertEqualObjects(view.string, @"heading");
    XCTAssertTrue(NSEqualRanges(view.selectedRange, NSMakeRange(0, 0)));
}

- (void)testPastingURLPreservesInlineMarkdownAndEncodesURLParenthesis {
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
        MPEditorView *view = [[MPEditorView alloc] initWithFrame:NSZeroRect];
        view.string = @"![logo](logo.png)";
        view.selectedRange = NSMakeRange(0, view.string.length);
        [view paste:nil];
        XCTAssertEqualObjects(view.string, @"[![logo](logo.png)](https://example.com/a%29)");
    } @finally {
        [board clearContents];
        if (savedItems.count) [board writeObjects:savedItems];
    }
}

- (void)testEditorGeometryMeasuresTrailingWhitespaceAfterComplexScript {
    MPEditorView *view = [[MPEditorView alloc] initWithFrame:NSMakeRect(0, 0, 400, 300)];
    view.scrollsPastEnd = YES;
    view.string = @"கொகொகொகொ\n\n\n";
    [view.layoutManager ensureLayoutForTextContainer:view.textContainer];
    NSLayoutManager *manager = view.layoutManager;
    NSUInteger length = view.string.length;
    XCTAssertGreaterThan(manager.numberOfGlyphs, length - 3,
                         @"Fixture must lay out more glyphs than characters");
    NSUInteger firstGlyph = [manager glyphIndexForCharacterAtIndex:length - 3];
    NSRect first = [manager lineFragmentRectForGlyphAtIndex:firstGlyph effectiveRange:NULL];
    NSRect extra = manager.extraLineFragmentRect;
    XCTAssertFalse(NSIsEmptyRect(extra));
    // The trailing newlines span from their first line through the extra line fragment.
    CGFloat expected = NSMaxY(extra) - NSMinY(first);
    [view performSelector:NSSelectorFromString(@"updateContentGeometry")];
    XCTAssertGreaterThan(expected, 0.0);
    XCTAssertEqualWithAccuracy([[view valueForKey:@"trailingHeight"] doubleValue],
                              expected, 0.01);
}

- (void)testIndentThenUnindentRoundTripsTextAndSelection {
    struct { NSString *input; NSRange range; NSString *padding; NSString *indented; NSRange indentedRange; } cases[] = {
        {@"a\n\nb", {0, 4}, @"    ", @"    a\n    \n    b", {4, 12}},
        {@"a\n\nb\n", {0, 5}, @"\t", @"\ta\n\t\n\tb\n", {1, 7}},
        {@"\n\nx", {0, 3}, @"    ", @"    \n    \n    x", {4, 11}},
        {@"ab\n\ncd", {1, 4}, @"    ", @"    ab\n    \n    cd", {5, 12}},
        {@"a\n\nb", {2, 0}, @"    ", @"a\n    \nb", {6, 0}},
    };
    for (NSUInteger i = 0; i < sizeof(cases) / sizeof(cases[0]); i++) {
        NSTextView *view = [[NSTextView alloc] initWithFrame:NSMakeRect(0, 0, 500, 300)];
        view.string = cases[i].input;
        view.selectedRange = cases[i].range;
        [view indentSelectedLinesWithPadding:cases[i].padding];
        XCTAssertEqualObjects(view.string, cases[i].indented, @"case %lu", (unsigned long)i);
        XCTAssertTrue(NSEqualRanges(view.selectedRange, cases[i].indentedRange),
                      @"case %lu: %@", (unsigned long)i, NSStringFromRange(view.selectedRange));
        [view unindentSelectedLines];
        XCTAssertEqualObjects(view.string, cases[i].input, @"case %lu", (unsigned long)i);
        XCTAssertTrue(NSEqualRanges(view.selectedRange, cases[i].range),
                      @"case %lu: %@", (unsigned long)i, NSStringFromRange(view.selectedRange));
    }
}

// kind: 0 spaces, 1 matching pair, 2 empty list item.
- (void)assertDeletionOfKind:(NSUInteger)kind delegateRefuses:(BOOL)refuses {
    NSTextView *view = [[NSTextView alloc] initWithFrame:NSMakeRect(0, 0, 500, 300)];
    MPMutationDelegate *delegate = [MPMutationDelegate new];
    delegate.manager = [NSUndoManager new];
    delegate.manager.groupsByEvent = NO;
    delegate.refusesChange = refuses;
    view.delegate = delegate;
    view.allowsUndo = YES;
    NSString *original = kind == 2 ? @"- " : kind == 1 ? @"()" : @"    x";
    view.string = original;
    NSRange originalSelection = NSMakeRange(kind == 2 ? 2 : kind == 1 ? 1 : 4, 0);
    view.selectedRange = originalSelection;
    [delegate.manager removeAllActions];
    __block NSUInteger notices = 0;
    id token = [NSNotificationCenter.defaultCenter
        addObserverForName:NSTextDidChangeNotification object:view queue:nil
        usingBlock:^(NSNotification *note) { notices++; }];
    [delegate.manager beginUndoGrouping];
    BOOL handled = kind == 2 ? [view completeNextListItem:YES]
                 : kind == 1 ? [view deleteMatchingCharactersAround:1]
                             : [view unindentForSpacesBefore:4];
    [delegate.manager endUndoGrouping];
    NSString *context = [NSString stringWithFormat:@"kind %lu, refuses %d", (unsigned long)kind, refuses];
    XCTAssertTrue(handled, @"%@", context);
    if (refuses) {
        XCTAssertEqualObjects(view.string, original, @"%@", context);
        XCTAssertEqual(notices, 0u, @"%@", context);
        XCTAssertTrue(NSEqualRanges(view.selectedRange, originalSelection), @"%@", context);
        if (delegate.manager.canUndo) {
            [delegate.manager undo];
            XCTAssertEqualObjects(view.string, original, @"%@", context);
            XCTAssertEqual(notices, 0u, @"%@", context);
        }
    } else {
        XCTAssertEqualObjects(view.string, kind == 2 ? @"\n" : kind == 1 ? @"" : @"x", @"%@", context);
        XCTAssertEqual(notices, kind == 2 ? 3u : 1u, @"%@", context);
        XCTAssertTrue(NSEqualRanges(view.selectedRange, NSMakeRange(kind == 2 ? 1 : 0, 0)), @"%@", context);
        XCTAssertTrue(delegate.manager.canUndo, @"%@", context);
        if (delegate.manager.canUndo) {
            [delegate.manager undo];
            XCTAssertEqualObjects(view.string, original, @"%@", context);
        }
    }
    [NSNotificationCenter.defaultCenter removeObserver:token];
}

- (void)testDeletionsNotifyDelegateAndRegisterUndo {
    for (NSUInteger kind = 0; kind < 3; kind++)
        [self assertDeletionOfKind:kind delegateRefuses:NO];
}

- (void)testDeletionsHonorDelegateRefusal {
    for (NSUInteger kind = 0; kind < 3; kind++)
        [self assertDeletionOfKind:kind delegateRefuses:YES];
}

- (void)drainMainQueue {
    XCTestExpectation *drained = [self expectationWithDescription:@"main queue drained"];
    NSBlockOperation *marker = [NSBlockOperation blockOperationWithBlock:^{ [drained fulfill]; }];
    for (NSOperation *operation in NSOperationQueue.mainQueue.operations)
        [marker addDependency:operation];
    [NSOperationQueue.mainQueue addOperation:marker];
    [self waitForExpectationsWithTimeout:10 handler:nil];
}

- (void)testEditorGeometryIsStableAcrossRepeatedUpdates {
    MPEditorView *view = [[MPEditorView alloc] initWithFrame:NSMakeRect(0, 0, 300, 200)];
    NSScrollView *scroll = [[NSScrollView alloc] initWithFrame:NSMakeRect(0, 0, 300, 200)];
    scroll.hasVerticalScroller = YES;
    scroll.documentView = view;
    view.string = @"hello\nworld";
    [view.layoutManager ensureLayoutForTextContainer:view.textContainer];
    view.scrollsPastEnd = YES;
    [self drainMainQueue];

    XCTAssertGreaterThan(scroll.contentSize.height, 0.0);
    XCTAssertFalse(NSEqualRects(view.contentRect, view.frame));
    NSRect expectedFrame = view.frame;
    NSRect expectedContent = view.contentRect;
    for (NSUInteger i = 0; i < 30; i++) {
        [view didChangeText];
        XCTAssertTrue(NSEqualRects(expectedFrame, view.frame), @"frame grew on update %lu", (unsigned long)i);
        XCTAssertTrue(NSEqualRects(expectedContent, view.contentRect), @"contentRect grew on update %lu", (unsigned long)i);
        view.string = @"hello\nworld";
        [view.layoutManager ensureLayoutForTextContainer:view.textContainer];
    }
    [self drainMainQueue];
    XCTAssertTrue(NSEqualRects(expectedFrame, view.frame));
    XCTAssertTrue(NSEqualRects(expectedContent, view.contentRect));

    view.string = [@"long line\n" stringByPaddingToLength:2000 withString:@"long line\n" startingAtIndex:0];
    [view.layoutManager ensureLayoutForTextContainer:view.textContainer];
    [view didChangeText];
    XCTAssertGreaterThan(view.frame.size.height, expectedFrame.size.height);
    XCTAssertGreaterThan(view.contentRect.size.height, expectedContent.size.height);

    view.string = @"hello\nworld";
    [view.layoutManager ensureLayoutForTextContainer:view.textContainer];
    [view didChangeText];
    XCTAssertTrue(NSEqualRects(expectedFrame, view.frame));
    XCTAssertTrue(NSEqualRects(expectedContent, view.contentRect));
}

- (void)testNewEmptyDocumentDoesNotOverwriteExistingFileAndReportsWriteFailure {
    NSURL *url = [NSURL fileURLWithPath:[self.tempDir stringByAppendingPathComponent:@"existing.md"]];
    NSData *content = [@"preserve me" dataUsingEncoding:NSUTF8StringEncoding];
    [content writeToURL:url atomically:YES];
    NSError *error = nil;
    XCTAssertNil([[NSDocumentController sharedDocumentController]
        createNewEmptyDocumentForURL:url display:NO error:&error]);
    XCTAssertNotNil(error);
    XCTAssertEqualObjects([NSData dataWithContentsOfURL:url], content);
    error = nil;
    NSURL *missingParent = [NSURL fileURLWithPath:[self.tempDir stringByAppendingPathComponent:@"missing/target.md"]];
    XCTAssertNil([[NSDocumentController sharedDocumentController]
        createNewEmptyDocumentForURL:missingParent display:NO error:&error]);
    XCTAssertNotNil(error);
}

- (void)testUniqueTemporaryFilesDoNotOverwrite {
    NSData *first = [@"first" dataUsingEncoding:NSUTF8StringEncoding];
    NSString *a = MPWriteDataToUniqueTemporaryFile(first, @"document.md", NULL);
    NSString *b = MPWriteDataToUniqueTemporaryFile([@"second" dataUsingEncoding:NSUTF8StringEncoding], @"document.md", NULL);
    XCTAssertNotNil(a);
    XCTAssertNotEqualObjects(a, b);
    XCTAssertEqualObjects([NSData dataWithContentsOfFile:a], first);
    [[NSFileManager defaultManager] removeItemAtPath:a.stringByDeletingLastPathComponent error:NULL];
    [[NSFileManager defaultManager] removeItemAtPath:b.stringByDeletingLastPathComponent error:NULL];
}

- (void)testFrontMatterClosingDelimiterMustOccupyWholeLine {
    NSString *input = @"---\ntitle: sample\n---not a delimiter\nbody";
    NSUInteger offset = NSNotFound;
    XCTAssertNil([input frontMatter:&offset]);
    XCTAssertEqual(offset, 0u);
}

- (void)testYAMLRejectsRecursiveAliasesAndClosesStream {
    NSInputStream *stream = [NSInputStream inputStreamWithData:
        [@"value: &value [*value]" dataUsingEncoding:NSUTF8StringEncoding]];
    NSError *error = nil;
    XCTAssertNil([YAMLSerialization objectsWithYAMLStream:stream
        options:kYAMLReadOptionStringScalars error:&error]);
    XCTAssertNotNil(error);
    XCTAssertEqual(stream.streamStatus, NSStreamStatusClosed);
}

- (void)testYAMLParseErrorsCloseStreamAndValidAliasesRemainReadable {
    NSInputStream *stream = [NSInputStream inputStreamWithData:
        [@"value: [" dataUsingEncoding:NSUTF8StringEncoding]];
    XCTAssertNil([YAMLSerialization objectsWithYAMLStream:stream
        options:kYAMLReadOptionStringScalars error:NULL]);
    XCTAssertEqual(stream.streamStatus, NSStreamStatusClosed);
    NSArray *objects = [YAMLSerialization objectsWithYAMLString:@"one: &one [é]\ntwo: *one"
        options:kYAMLReadOptionStringScalars error:NULL];
    XCTAssertEqualObjects([objects.firstObject objectForKey:@"two"], (@[@"é"]));
    XCTAssertNil([YAMLSerialization objectWithYAMLString:@""
        options:kYAMLReadOptionStringScalars error:NULL]);
}

- (void)testYAMLRejectsExponentialAliasGraph {
    NSMutableString *yaml = [NSMutableString stringWithString:@"n0: &n0 [x, x]\n"];
    for (NSUInteger i = 1; i <= 18; i++)
        [yaml appendFormat:@"n%lu: &n%lu [*n%lu, *n%lu]\n", i, i, i - 1, i - 1];
    [yaml appendString:@"title: *n18\n"];
    NSError *error = nil;
    XCTAssertNil([YAMLSerialization objectWithYAMLString:yaml
        options:kYAMLReadOptionStringScalars error:&error]);
    XCTAssertEqual(error.code, kYAMLErrorInvalidYamlObject);
}

- (void)testYAMLRejectsScalarAmplificationThroughAliases {
    NSMutableString *yaml = [NSMutableString stringWithString:@"scalar: &s '"];
    [yaml appendString:[@"" stringByPaddingToLength:65536 withString:@"x" startingAtIndex:0]];
    [yaml appendString:@"'\ntitle: [*s"];
    for (NSUInteger i = 1; i < 300; i++)
        [yaml appendString:@", *s"];
    [yaml appendString:@"]\n"];
    NSError *error = nil;
    XCTAssertNil([YAMLSerialization objectWithYAMLString:yaml
        options:kYAMLReadOptionStringScalars error:&error]);
    XCTAssertEqual(error.code, kYAMLErrorInvalidYamlObject);
}

- (void)testYAMLAliasChainDepthLimitAppliesToMemoizedAliases {
    NSMutableString *yaml = [NSMutableString stringWithString:@"n0: &n0 x\n"];
    for (NSUInteger i = 1; i <= 260; i++)
        [yaml appendFormat:@"n%lu: &n%lu [*n%lu]\n", i, i, i - 1];
    NSError *error = nil;
    XCTAssertNil([YAMLSerialization objectWithYAMLString:yaml
        options:kYAMLReadOptionStringScalars error:&error]);
    XCTAssertEqual(error.code, kYAMLErrorInvalidYamlObject);
}

- (void)testYAMLWriterPreservesUnicodeAndEmitsEachDocument {
    NSError *error = nil;
    NSArray *documents = @[@{@"title": @"é漢😀"}, @{@"title": @"second"}];
    NSData *yaml = [YAMLSerialization YAMLDataWithObject:documents
        options:kYAMLWriteOptionMultipleDocuments error:&error];
    XCTAssertNotNil(yaml);
    XCTAssertNil(error);
    NSArray *decoded = [YAMLSerialization objectsWithYAMLData:yaml
        options:kYAMLReadOptionStringScalars error:&error];
    XCTAssertEqual(decoded.count, 2u);
    XCTAssertEqualObjects([decoded[0] objectForKey:@"title"], @"é漢😀");
    XCTAssertEqualObjects([decoded[1] objectForKey:@"title"], @"second");
}

- (void)testYAMLWriterRejectsRecursiveAndUnsupportedObjects {
    NSMutableArray *recursive = [NSMutableArray array];
    [recursive addObject:recursive];
    NSError *error = nil;
    XCTAssertNil([YAMLSerialization YAMLDataWithObject:recursive
        options:kYAMLWriteOptionSingleDocument error:&error]);
    XCTAssertNotNil(error);
    [recursive removeAllObjects];
    XCTAssertNil([YAMLSerialization YAMLDataWithObject:NSObject.new
        options:kYAMLWriteOptionSingleDocument error:NULL]);
}

- (void)testYAMLWriterReportsOutputStreamFailure {
    MPAuditOutputStream *stream = [[MPAuditOutputStream alloc] init];
    stream.backingStream = [NSOutputStream outputStreamToFileAtPath:
        [self.tempDir stringByAppendingPathComponent:@"missing/output.yaml"] append:NO];
    NSError *error = nil;
    XCTAssertFalse([YAMLSerialization writeObject:@{@"title": @"sample"}
        toYAMLStream:stream options:kYAMLWriteOptionSingleDocument error:&error]);
    XCTAssertNotNil(error);
    XCTAssertTrue(stream.didClose);
}

- (void)testYAMLMutabilityOptionsAreIndependent {
    id immutable = [YAMLSerialization objectWithYAMLString:@"[hello, [world]]"
        options:kYAMLReadOptionStringScalars error:NULL];
    XCTAssertFalse([immutable isKindOfClass:NSMutableArray.class]);
    XCTAssertFalse([immutable[1] isKindOfClass:NSMutableArray.class]);
    id containers = [YAMLSerialization objectWithYAMLString:@"[hello]"
        options:kYAMLReadOptionStringScalars | kYAMLReadOptionMutableContainers error:NULL];
    XCTAssertTrue([containers isKindOfClass:NSMutableArray.class]);
    XCTAssertFalse([containers[0] isKindOfClass:NSMutableString.class]);
    id leaves = [YAMLSerialization objectWithYAMLString:@"[hello]"
        options:kYAMLReadOptionStringScalars | kYAMLReadOptionMutableContainersAndLeaves error:NULL];
    XCTAssertTrue([leaves[0] isKindOfClass:NSMutableString.class]);
}

- (void)testYAMLCollectionKeysArePopulatedBeforeDictionaryCopiesThem {
    NSArray *cases = @[@"? [a, b]\n: value\n",
                       @"? {a: b}\n: value\n",
                       @"one: &key [a, b]\n? *key\n: value\n",
                       @"? [{a: b}]\n: value\n"];
    NSArray *options = @[@(kYAMLReadOptionStringScalars),
                         @(kYAMLReadOptionStringScalars | kYAMLReadOptionMutableContainers),
                         @(kYAMLReadOptionStringScalars | kYAMLReadOptionMutableContainersAndLeaves)];
    for (NSNumber *option in options) {
        for (NSString *yaml in cases) {
            NSError *error = nil;
            id document = [YAMLSerialization objectWithYAMLString:yaml
                options:option.unsignedIntegerValue error:&error];
            XCTAssertNotNil(document);
            XCTAssertNil(error);
            id collectionKey = nil;
            for (id key in [document allKeys])
                if (![key isKindOfClass:NSString.class]) collectionKey = key;
            XCTAssertNotNil(collectionKey);
            XCTAssertEqualObjects([document objectForKey:collectionKey], @"value");
            if ([collectionKey isKindOfClass:NSArray.class]) {
                if ([collectionKey count] == 2)
                    XCTAssertEqualObjects(collectionKey, (@[@"a", @"b"]));
                else
                    XCTAssertEqualObjects([collectionKey[0] objectForKey:@"a"], @"b");
            } else {
                XCTAssertEqualObjects([collectionKey objectForKey:@"a"], @"b");
            }
        }
    }
}

- (void)testYAMLStringWriterReturnsNilOnSerializationFailure {
    NSError *error = nil;
    XCTAssertNil([YAMLSerialization YAMLStringWithObject:NSObject.new
        options:kYAMLWriteOptionSingleDocument error:&error]);
    XCTAssertNotNil(error);
    XCTAssertNil([YAMLSerialization YAMLStringWithObject:nil
        options:kYAMLWriteOptionSingleDocument error:NULL]);
    NSString *yaml = [YAMLSerialization YAMLStringWithObject:@{@"title": @"é漢😀"}
        options:kYAMLWriteOptionSingleDocument error:&error];
    XCTAssertNotNil(yaml);
    XCTAssertNil(error);
    id decoded = [YAMLSerialization objectWithYAMLString:yaml
        options:kYAMLReadOptionStringScalars error:&error];
    XCTAssertEqualObjects([decoded objectForKey:@"title"], @"é漢😀");
}

- (void)testEmptyPasteboardDoesNotProduceURL {
    NSPasteboard *pasteboard = [NSPasteboard pasteboardWithUniqueName];
    [pasteboard clearContents];
    XCTAssertNil([pasteboard URLForType:NSPasteboardTypeString]);
    [pasteboard releaseGlobally];
}

- (void)testMalformedTextClippingReturnsFilePath {
    NSURL *url = [NSURL fileURLWithPath:[self.tempDir stringByAppendingPathComponent:@"bad.textClipping"]];
    for (id value in @[@"invalid dictionary", @{@"public.utf8-plain-text": @42}]) {
        NSData *data = [NSPropertyListSerialization dataWithPropertyList:@{@"UTI-Data": value}
            format:NSPropertyListBinaryFormat_v1_0 options:0 error:NULL];
        [data writeToURL:url atomically:YES];
        XCTAssertEqualObjects([[FileURLInlining alloc] initWithURL:url].inlineContent, url.path);
    }
}

- (void)testJavaScriptJSONPreservesUnicode {
    XCTAssertEqualObjects(MPGetObjectFromJavaScript(@"var value = {text:'é漢😀'};", @"value"),
                          (@{@"text": @"é漢😀"}));
}

- (void)testJavaScriptMissingAndUnserializableValuesReturnNil {
    XCTAssertNil(MPGetObjectFromJavaScript(@"var value = 1;", @"missing"));
    XCTAssertNil(MPGetObjectFromJavaScript(@"var value = function() {};", @"value"));
    XCTAssertNil(MPGetObjectFromJavaScript(@"var value = {}; value.self = value;", @"value"));
}

- (void)testYAMLWriterRoundTripsEmptyStringValues {
    NSError *error = nil;
    NSString *yaml = [YAMLSerialization YAMLStringWithObject:@{@"k": @""}
        options:kYAMLWriteOptionSingleDocument error:&error];
    XCTAssertNotNil(yaml);
    XCTAssertNil(error);
    id decoded = [YAMLSerialization objectWithYAMLString:yaml
        options:kYAMLReadOptionStringScalars error:&error];
    XCTAssertEqualObjects([decoded objectForKey:@"k"], @"");
    XCTAssertNil(error);
}

@end
