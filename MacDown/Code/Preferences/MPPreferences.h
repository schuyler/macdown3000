//
//  MPPreferences.h
//  MacDown 3000
//
//  Created by Tzu-ping Chung  on 7/06/2014.
//  Copyright (c) 2014 Tzu-ping Chung . All rights reserved.
//

#import <PAPreferences/PAPreferences.h>


extern NSString * const MPDidDetectFreshInstallationNotification;


typedef NS_ENUM(NSInteger, MPAppAppearance) {
    MPAppAppearanceSystem = 0,
    MPAppAppearanceLight  = 1,
    MPAppAppearanceDark   = 2,
};


@interface MPPreferences : PAPreferences

@property (assign) NSString *firstVersionInstalled;
@property (assign) NSString *latestVersionInstalled;
@property (assign) BOOL updateIncludesPreReleases;
@property (assign) BOOL supressesUntitledDocumentOnLaunch;
@property (assign) BOOL createFileForLinkTarget;

// Extension flags.
@property (assign) BOOL extensionIntraEmphasis;
@property (assign) BOOL extensionTables;
@property (assign) BOOL extensionFencedCode;
@property (assign) BOOL extensionAutolink;
@property (assign) BOOL extensionStrikethough;
@property (assign) BOOL extensionUnderline;
@property (assign) BOOL extensionSuperscript;
@property (assign) BOOL extensionHighlight;
@property (assign) BOOL extensionFootnotes;
@property (assign) BOOL extensionQuote;
@property (assign) BOOL extensionSmartyPants;

@property (assign) BOOL markdownManualRender;

@property (assign) NSDictionary *editorBaseFontInfo;
@property (assign) BOOL editorAutoIncrementNumberedLists;
@property (assign) BOOL editorConvertTabs;
@property (assign) BOOL editorInsertPrefixInBlock;
@property (assign) BOOL editorCompleteMatchingCharacters;
@property (assign) BOOL editorSyncScrolling;
@property (assign) BOOL editorSmartHome;
@property (assign) NSString *editorStyleName;
@property (assign) NSInteger appAppearance;
@property (assign) BOOL themesFollowAppearance;
@property (assign) NSString *editorDarkStyleName;
@property (assign) CGFloat editorHorizontalInset;
@property (assign) CGFloat editorVerticalInset;
@property (assign) CGFloat editorLineSpacing;
@property (assign) BOOL editorWidthLimited;
@property (assign) CGFloat editorMaximumWidth;
@property (assign) BOOL editorOnRight;
@property (assign) BOOL editorStartInPreviewMode;
@property (assign) BOOL editorShowWordCount;
@property (assign) NSInteger editorWordCountType;
@property (assign) NSInteger editorSelectionWordCountType;
@property (assign) BOOL editorAutoSave;
@property (assign) BOOL editorScrollsPastEnd;
@property (assign) BOOL editorEnsuresNewlineAtEndOfFile;
@property (assign) BOOL editorShowsInvisibleCharacters;
@property (assign) NSInteger editorUnorderedListMarkerType;

@property (assign) BOOL previewZoomRelativeToBaseFontSize;
@property (assign) CGFloat documentZoomLevel;

@property (assign) NSString *htmlTemplateName;
@property (assign) NSString *htmlStyleName;
@property (assign) NSString *htmlDarkStyleName;
@property (assign) BOOL htmlDetectFrontMatter;
@property (assign) BOOL htmlTaskList;
@property (assign) BOOL htmlHideHorizontalRules;
@property (assign) BOOL htmlHardWrap;
@property (assign) BOOL htmlMathJax;
@property (assign) BOOL htmlMathJaxInlineDollar;
@property (assign) BOOL htmlSyntaxHighlighting;
@property (assign) NSString *htmlHighlightingThemeName;
@property (assign) BOOL htmlLineNumbers;
@property (assign) BOOL htmlGraphviz;
@property (assign) BOOL htmlMermaid;
@property (assign) NSInteger htmlCodeBlockAccessory;
@property (assign) NSURL *htmlDefaultDirectoryUrl;
@property (assign) BOOL htmlRendersTOC;

// Calculated values.
@property (readonly) NSString *editorBaseFontName;
@property (readonly) CGFloat editorBaseFontSize;
@property (nonatomic, assign) NSFont *editorBaseFont;
@property (readonly) NSString *editorUnorderedListMarker;
// The theme and style names for the app's effective appearance when
// themesFollowAppearance is on, else editorStyleName / htmlStyleName. Setting
// writes the half that getting reads.
@property (assign) NSString *effectiveEditorStyleName;
@property (assign) NSString *effectiveHtmlStyleName;
// nil for System.
@property (readonly) NSAppearance *applicationAppearance;

- (instancetype)init;

@end


// Composes user-facing preferences into the flag bitmasks Hoedown expects.
// Implemented in MPDocument.m.
@interface MPPreferences (Hoedown)

@property (nonatomic, readonly) int extensionFlags;
@property (nonatomic, readonly) int rendererFlags;

@end
