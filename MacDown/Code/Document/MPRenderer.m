//
//  MPRenderer.m
//  MacDown 3000
//
//  Created by Tzu-ping Chung  on 26/6.
//  Copyright (c) 2014 Tzu-ping Chung . All rights reserved.
//

#import "MPRenderer.h"
#import <limits.h>
#import <hoedown/html.h>
#import <hoedown/document.h>
#import <HBHandlebars/HBHandlebars.h>
#import "hoedown_html_patch.h"
#import "NSJSONSerialization+File.h"
#import "NSString+Lookup.h"
#import "MPUtilities.h"
#import "MPAsset.h"
#import "MPPreferences.h"
#import "MPHTMLResourceURLs.h"

// Warning: If the version of MathJax is ever updated, please check the status
// of https://github.com/mathjax/MathJax/issues/548. If the fix has been merged
// in to MathJax, then the MathJax.js redirect can be removed from MPDocument's
// WebResourceLoadDelegate and MathJax.js can be removed from this project. The
// delegate's font redirect still serves the bundled TeX fonts.
NSString * const kMPMathJaxCDN =
    @"https://cdnjs.cloudflare.com/ajax/libs/mathjax/2.7.3/MathJax.js"
    @"?config=TeX-AMS-MML_HTMLorMML";
static NSString * const kMPPrismScriptDirectory = @"Prism/components";
static NSString * const kMPPrismThemeDirectory = @"Prism/themes";
static NSString * const kMPPrismPluginDirectory = @"Prism/plugins";
static size_t kMPRendererNestingLevel = SIZE_MAX;
static int kMPRendererTOCLevel = 6;  // h1 to h6.
static const NSTimeInterval kMPRendererLoadingPollInterval = 0.01;


NS_INLINE NSURL *MPExtensionURL(NSString *name, NSString *extension)
{
    NSBundle *bundle = [NSBundle mainBundle];
    NSURL *url = [bundle URLForResource:name withExtension:extension
                           subdirectory:@"Extensions"];
    return url;
}

NS_INLINE NSURL *MPPrismPluginURL(NSString *name, NSString *extension)
{
    NSBundle *bundle = [NSBundle mainBundle];
    NSString *dirPath =
        [NSString stringWithFormat:@"%@/%@", kMPPrismPluginDirectory, name];

    NSString *filename = [NSString stringWithFormat:@"prism-%@.min", name];
    NSURL *url = [bundle URLForResource:filename withExtension:extension
                           subdirectory:dirPath];
    if (url)
        return url;

    filename = [NSString stringWithFormat:@"prism-%@", name];
    url = [bundle URLForResource:filename withExtension:extension
                    subdirectory:dirPath];
    return url;
}

NS_INLINE NSArray *MPPrismScriptURLsForLanguage(NSString *language)
{
    NSURL *baseUrl = nil;
    NSURL *extraUrl = nil;
    NSBundle *bundle = [NSBundle mainBundle];

    language = [language lowercaseString];
    NSString *baseFileName =
        [NSString stringWithFormat:@"prism-%@", language];
    NSString *extraFileName =
        [NSString stringWithFormat:@"prism-%@-extras", language];

    for (NSString *ext in @[@"min.js", @"js"])
    {
        if (!baseUrl)
        {
            baseUrl = [bundle URLForResource:baseFileName withExtension:ext
                                subdirectory:kMPPrismScriptDirectory];
        }
        if (!extraUrl)
        {
            extraUrl = [bundle URLForResource:extraFileName withExtension:ext
                                 subdirectory:kMPPrismScriptDirectory];
        }
    }

    NSMutableArray *urls = [NSMutableArray array];
    if (baseUrl)
        [urls addObject:baseUrl];
    if (extraUrl)
        [urls addObject:extraUrl];
    return urls;
}

// Lowercases a link reference label and collapses each run of whitespace
// in it, so that labels Hoedown treats as the same label compare equal.
NS_INLINE NSString *MPNormalizedLinkLabel(NSString *label)
{
    static NSRegularExpression *spaceRegex = nil;
    static dispatch_once_t spaceToken;
    dispatch_once(&spaceToken, ^{
        spaceRegex = [[NSRegularExpression alloc] initWithPattern:@"\\s+"
                                                          options:0
                                                            error:NULL];
    });
    NSRange range = NSMakeRange(0, label.length);
    label = [spaceRegex stringByReplacingMatchesInString:label options:0
                                                   range:range
                                            withTemplate:@" "];
    return label.lowercaseString;
}

// The normalized labels of the link reference definitions ("[label]: url")
// in text. With footnotes on, "[^label]:" defines a footnote instead.
NS_INLINE NSSet *MPLinkReferenceLabels(NSString *text, BOOL footnotes)
{
    static NSRegularExpression *labelRegex = nil;
    static dispatch_once_t labelToken;
    dispatch_once(&labelToken, ^{
        NSString *pattern = @"^\\x{FEFF}? {0,3}\\[([^\\]\\n]+)\\]:";
        NSRegularExpressionOptions ops =
            NSRegularExpressionAnchorsMatchLines;
        labelRegex = [[NSRegularExpression alloc] initWithPattern:pattern
                                                          options:ops
                                                            error:NULL];
    });

    NSMutableSet *labels = [NSMutableSet set];
    NSArray *matches = [labelRegex matchesInString:text options:0
                                             range:NSMakeRange(0, text.length)];
    for (NSTextCheckingResult *match in matches)
    {
        NSString *label = [text substringWithRange:[match rangeAtIndex:1]];
        if (footnotes && [label hasPrefix:@"^"])
            continue;
        [labels addObject:MPNormalizedLinkLabel(label)];
    }
    return labels;
}

// Whether the nearest bracket before location, within its paragraph, is an
// opening one. A blank line ends the paragraph.
NS_INLINE BOOL MPFollowsOpenBracket(NSString *text, NSUInteger location)
{
    BOOL blankSoFar = NO;   // The line being scanned has only spaces or tabs.
    for (NSUInteger i = location; i > 0; i--)
    {
        unichar c = [text characterAtIndex:i - 1];
        if (c == '[')
            return YES;
        if (c == ']')
            return NO;
        if (c == '\n')
        {
            if (blankSoFar)
                return NO;
            blankSoFar = YES;
        }
        else if (c != ' ' && c != '\t')
        {
            blankSoFar = NO;
        }
    }
    return NO;
}

// Ranges of fenced code at the margin, each from the start of the line
// after the opening fence to the end of the closing fence line. A fence
// opens a block only where Hoedown will see it at the start of a block
// once the fence pass has run; the scan stops at the first fence that
// doesn't, since pairing it would put every later block out of phase.
// Fences indented by one to three spaces are ignored. A block left open at
// the end of the text gives no range.
NS_INLINE NSArray<NSValue *> *MPFencedCodeRanges(
    NSString *text, int flags, NSRegularExpression *fenceRegex)
{
    NSMutableArray<NSValue *> *ranges = [NSMutableArray array];
    if (!(flags & HOEDOWN_EXT_FENCED_CODE))
        return ranges;

    // The lookahead copies parse_codefence(): a line with another run of
    // three fence characters after the info string is a code span.
    static NSRegularExpression *lineRegex = nil;
    static dispatch_once_t lineToken;
    dispatch_once(&lineToken, ^{
        NSString *pattern = @"^(`{3,}+(?![^\\n]*```)|~{3,}+(?![^\\n]*~~~))"
                            @"([^\\n]*)$";
        lineRegex = [[NSRegularExpression alloc]
            initWithPattern:pattern
                    options:NSRegularExpressionAnchorsMatchLines
                      error:NULL];
    });

    NSCharacterSet *blanks =
        [NSCharacterSet characterSetWithCharactersInString:@" \t"];
    NSString *opener = nil;
    NSUInteger contentStart = 0;
    NSArray *lines = [lineRegex matchesInString:text options:0
                                          range:NSMakeRange(0, text.length)];
    for (NSTextCheckingResult *line in lines)
    {
        NSString *run = [text substringWithRange:[line rangeAtIndex:1]];
        NSString *rest = [text substringWithRange:[line rangeAtIndex:2]];
        if (opener)
        {
            // Hoedown closes on the same run, followed only by blanks.
            if ([run isEqualToString:opener]
                    && [rest stringByTrimmingCharactersInSet:blanks].length == 0)
            {
                NSRange range = NSMakeRange(
                    contentStart, NSMaxRange(line.range) - contentStart);
                [ranges addObject:[NSValue valueWithRange:range]];
                opener = nil;
            }
            continue;
        }

        NSUInteger start = line.range.location;
        if (start > 0)
        {
            NSRange previous =
                [text lineRangeForRange:NSMakeRange(start - 1, 0)];
            NSString *previousLine = [text substringWithRange:previous];
            if ([previousLine stringByTrimmingCharactersInSet:
                    [NSCharacterSet whitespaceAndNewlineCharacterSet]].length)
            {
                // Trusted only if the fence pass will separate the lines.
                NSTextCheckingResult *pass = [fenceRegex
                    firstMatchInString:text options:NSMatchingAnchored
                                 range:NSMakeRange(previous.location,
                                         text.length - previous.location)];
                if (!pass || [pass rangeAtIndex:2].location != start)
                    break;
            }
        }
        opener = run;
        contentStart = NSMaxRange(line.range) + 1;
    }
    return ranges;
}

// regex's replacements with template, except matches whose group 2 starts
// inside one of ranges. Group 2 must be the line the replacement changes.
// ranges must be ascending and disjoint.
NS_INLINE NSString *MPReplaceMatchesOutsideRanges(
    NSString *text, NSRegularExpression *regex, NSString *template,
    NSArray<NSValue *> *ranges)
{
    NSMutableString *result = [NSMutableString stringWithCapacity:text.length];
    NSUInteger copied = 0, next = 0, count = ranges.count;
    NSArray *matches = [regex matchesInString:text options:0
                                        range:NSMakeRange(0, text.length)];
    for (NSTextCheckingResult *match in matches)
    {
        NSUInteger location = [match rangeAtIndex:2].location;
        while (next < count && NSMaxRange(ranges[next].rangeValue) <= location)
            next++;
        if (next < count && NSLocationInRange(location, ranges[next].rangeValue))
            continue;
        [result appendString:[text substringWithRange:
            NSMakeRange(copied, match.range.location - copied)]];
        [result appendString:[regex replacementStringForResult:match
                                                      inString:text
                                                        offset:0
                                                      template:template]];
        copied = NSMaxRange(match.range);
    }
    [result appendString:[text substringFromIndex:copied]];
    return result;
}

// text with regex's replacements by template applied to each of ranges, each
// range matched on its own. ranges must be ascending and disjoint.
NS_INLINE NSString *MPReplaceMatchesInRanges(
    NSString *text, NSRegularExpression *regex, NSString *template,
    NSArray<NSValue *> *ranges)
{
    NSMutableString *result = [NSMutableString stringWithCapacity:text.length];
    NSUInteger copied = 0;
    for (NSValue *value in ranges)
    {
        NSRange range = value.rangeValue;
        NSString *part = [text substringWithRange:range];
        [result appendString:[text substringWithRange:
            NSMakeRange(copied, range.location - copied)]];
        [result appendString:[regex
            stringByReplacingMatchesInString:part options:0
                                       range:NSMakeRange(0, part.length)
                                withTemplate:template]];
        copied = NSMaxRange(range);
    }
    [result appendString:[text substringFromIndex:copied]];
    return result;
}

/**
 * Preprocess markdown to work around Hoedown parser limitations.
 *
 * Handles:
 * - Issue #254: Lists immediately after paragraphs (insert blank line)
 * - Issue #36: Fenced code blocks immediately after text (insert blank line)
 * - Issue #37: Square brackets in code blocks parsed as reference links
 * - Issue #25: Adjacent shortcut-style links not rendering correctly
 *
 * The list and fence passes skip fenced blocks whose fences are at the margin
 * and pair cleanly, and leave everything from the first fence line they can't
 * place onward as it is.
 *
 * KNOWN EDGE CASES (intentionally not handled for simplicity):
 * - Blockquotes may need special handling
 */
NS_INLINE NSString *MPPreprocessMarkdown(NSString *text, int flags)
{
    if (!text.length)
        return text;

    // Normalize Windows CRLF to LF (Issue #382). Handles content arriving via
    // paste or programmatic assignment that bypasses readFromData:ofType:error:.
    text = [text stringByReplacingOccurrencesOfString:@"\r\n" withString:@"\n"];

    // Lists after paragraphs (Issue #254)
    static NSRegularExpression *listRegex = nil;
    static dispatch_once_t listToken;
    dispatch_once(&listToken, ^{
        NSString *pattern = @"^(?![ \\t]*[-*+][ \\t])(?![ \\t]*\\d+\\.[ \\t])(.+)\\n([-*+]|\\d+\\.)[ \\t]";
        listRegex = [[NSRegularExpression alloc] initWithPattern:pattern
                                                         options:NSRegularExpressionAnchorsMatchLines
                                                           error:NULL];
    });

    // Fenced code blocks after text (Issue #36)
    // Lookahead ensures we only match OPENING fences (followed by content),
    // not closing fences (followed by end of string or blank line).
    static NSRegularExpression *fenceRegex = nil;
    static dispatch_once_t fenceToken;
    dispatch_once(&fenceToken, ^{
        NSString *pattern = @"^(\\S.*)\\n(`{3,}|~{3,})(?=\\S|\\n.)";
        fenceRegex = [[NSRegularExpression alloc] initWithPattern:pattern
                                                          options:NSRegularExpressionAnchorsMatchLines
                                                            error:NULL];
    });

    // Fenced code block content (Issue #37)
    // Matches fence, optional language, content, closing fence.
    static NSRegularExpression *blockRegex = nil;
    static dispatch_once_t blockToken;
    dispatch_once(&blockToken, ^{
        NSString *pattern = @"(`{3,}|~{3,})([^\\n]*)\\n([\\s\\S]*?)\\n\\1";
        blockRegex = [[NSRegularExpression alloc] initWithPattern:pattern
                                                          options:0
                                                            error:NULL];
    });

    // Adjacent shortcut links (Issue #25)
    // Matches [text] followed by whitespace then [, indicating adjacent links.
    // Converts to explicit form [text][] to disambiguate for Hoedown.
    // Requires whitespace to avoid matching [text][ref] (explicit reference links).
    // Uses negative lookbehind (?<!\]) to avoid matching the ref part of [text][ref]
    // when it appears before another [ on a different line.
    // The text holds no bracket. The lookahead captures the text of the
    // bracket that follows, when that bracket closes.
    static NSRegularExpression *shortcutRegex = nil;
    static dispatch_once_t shortcutToken;
    dispatch_once(&shortcutToken, ^{
        NSString *pattern = @"(?<!\\])\\[([^\\[\\]]+)\\](\\s+)"
                            @"(?=\\[(?:([^\\]]*)\\])?)";
        shortcutRegex = [[NSRegularExpression alloc] initWithPattern:pattern
                                                             options:0
                                                               error:NULL];
    });

    // Reference-like lines (Issue #37)
    // Matches a line Hoedown's is_ref() or is_footnote() could take for a
    // definition: at most three spaces, then [id] and ": ". Inside fenced
    // blocks that MPFencedCodeRanges places, a line needs only the colon.
    static NSRegularExpression *referenceRegex = nil;
    static NSRegularExpression *codeReferenceRegex = nil;
    static dispatch_once_t referenceToken;
    dispatch_once(&referenceToken, ^{
        NSRegularExpressionOptions ops =
            NSRegularExpressionAnchorsMatchLines;
        referenceRegex = [[NSRegularExpression alloc]
            initWithPattern:@"^( {0,3}\\[[^\\]\\n]*\\]): "
                    options:ops error:NULL];
        codeReferenceRegex = [[NSRegularExpression alloc]
            initWithPattern:@"^( {0,3}\\[[^\\]\\n]*\\]):"
                    options:ops error:NULL];
    });

    NSString *result = text;
    result = MPReplaceMatchesOutsideRanges(
        result, listRegex, @"$1\n\n$2 ",
        MPFencedCodeRanges(result, flags, fenceRegex));
    result = MPReplaceMatchesOutsideRanges(
        result, fenceRegex, @"$1\n\n$2",
        MPFencedCodeRanges(result, flags, fenceRegex));

    // Issue #25: Convert shortcut links to explicit form when followed by [
    // A match is left as typed when no link reference is involved: its text
    // is on one line and is not a reference label, neither is the text of
    // the bracket that follows, and no bracket is open before it. Hoedown
    // would render the [] as text there.
    NSSet *labels = MPLinkReferenceLabels(
        result, (flags & HOEDOWN_EXT_FOOTNOTES) != 0);
    NSMutableString *rewritten = [result mutableCopy];
    NSArray *shortcuts =
        [shortcutRegex matchesInString:result options:0
                                 range:NSMakeRange(0, result.length)];
    for (NSTextCheckingResult *match in [shortcuts reverseObjectEnumerator])
    {
        NSRange textRange = [match rangeAtIndex:1];
        NSRange nextRange = [match rangeAtIndex:3];
        NSString *label = [result substringWithRange:textRange];
        // char_link() handles [^…] as a footnote reference and never reads
        // the bracket after it.
        if ((flags & HOEDOWN_EXT_FOOTNOTES) && [label hasPrefix:@"^"])
            continue;
        NSString *next = nil;
        if (nextRange.location != NSNotFound)
            next = [result substringWithRange:nextRange];

        BOOL isReference =
            [labels containsObject:MPNormalizedLinkLabel(label)]
            || (next && [labels containsObject:MPNormalizedLinkLabel(next)]);
        if (!isReference
                && [label rangeOfString:@"\n"].location == NSNotFound
                && !MPFollowsOpenBracket(result, match.range.location))
            continue;
        [rewritten insertString:@"[]" atIndex:NSMaxRange(textRange) + 1];
    }
    result = rewritten;

    // Issue #37: Break reference link pattern inside fenced code blocks.
    // Hoedown's is_ref() matches [id]: patterns before code blocks are parsed.
    // Insert zero-width space between ] and : on the lines it could match.
    NSMutableString *mut = [MPReplaceMatchesInRanges(
        result, codeReferenceRegex, @"$1\u200B:",
        MPFencedCodeRanges(result, flags, fenceRegex)) mutableCopy];
    NSArray *blocks = [blockRegex matchesInString:mut options:0
                                            range:NSMakeRange(0, mut.length)];
    for (NSTextCheckingResult *match in [blocks reverseObjectEnumerator]) {
        NSRange contentRange = [match rangeAtIndex:3];
        NSString *content = [mut substringWithRange:contentRange];
        NSRange range = NSMakeRange(0, content.length);
        content = [referenceRegex
            stringByReplacingMatchesInString:content options:0 range:range
                                withTemplate:@"$1\u200B: "];
        [mut replaceCharactersInRange:contentRange withString:content];
    }
    return mut;
}

NS_INLINE NSString *MPHTMLWithGitHubAlertBlocks(NSString *html)
{
    if (!html.length)
        return html;

    static NSRegularExpression *alertRegex = nil;
    static NSDictionary<NSString *, NSString *> *titles = nil;
    static dispatch_once_t alertToken;
    dispatch_once(&alertToken, ^{
        NSString *pattern =
            @"<blockquote>\\s*<p>\\[!(NOTE|TIP|IMPORTANT|WARNING|CAUTION)\\]"
             "(?:\\s*<br\\s*/?>)?\\s*([\\s\\S]*?)</p>([\\s\\S]*?)</blockquote>";
        alertRegex = [[NSRegularExpression alloc] initWithPattern:pattern
                                                          options:NSRegularExpressionCaseInsensitive
                                                            error:NULL];
        titles = @{
            @"note": @"Note",
            @"tip": @"Tip",
            @"important": @"Important",
            @"warning": @"Warning",
            @"caution": @"Caution"
        };
    });

    NSMutableString *result = [html mutableCopy];
    NSArray<NSTextCheckingResult *> *matches =
        [alertRegex matchesInString:result options:0
                              range:NSMakeRange(0, result.length)];
    NSCharacterSet *whitespaceAndNewline =
        [NSCharacterSet whitespaceAndNewlineCharacterSet];
    for (NSTextCheckingResult *match in [matches reverseObjectEnumerator])
    {
        NSString *kind = [[result substringWithRange:[match rangeAtIndex:1]]
            lowercaseString];
        NSString *firstParagraph = [[result substringWithRange:[match rangeAtIndex:2]]
            stringByTrimmingCharactersInSet:whitespaceAndNewline];
        NSString *remainingHTML = [result substringWithRange:[match rangeAtIndex:3]];

        NSMutableString *body = [NSMutableString string];
        if (firstParagraph.length)
            [body appendFormat:@"<p>%@</p>\n", firstParagraph];
        [body appendString:remainingHTML];

        NSString *replacement = [NSString stringWithFormat:
            @"<div class=\"markdown-alert markdown-alert-%@\">\n"
             "<p class=\"markdown-alert-title\">%@</p>\n"
             "%@</div>",
            kind, titles[kind], body];
        [result replaceCharactersInRange:match.range withString:replacement];
    }
    return result;
}

NS_INLINE NSString *MPHTMLFromMarkdown(
    NSString *text, int flags, BOOL smartypants, NSString *frontMatter,
    hoedown_renderer *htmlRenderer, hoedown_renderer *tocRenderer)
{
    // Preprocess markdown for Hoedown compatibility (Issues #254, #36, #37)
    text = MPPreprocessMarkdown(text, flags);

    NSData *inputData = [text dataUsingEncoding:NSUTF8StringEncoding];
    hoedown_document *document = hoedown_document_new(
        htmlRenderer, flags, kMPRendererNestingLevel);
    hoedown_buffer *ob = hoedown_buffer_new(64);
    hoedown_document_render(document, ob, inputData.bytes, inputData.length);
    if (smartypants)
    {
        hoedown_buffer *ib = ob;
        ob = hoedown_buffer_new(64);
        hoedown_html_smartypants(ob, ib->data, ib->size);
        hoedown_buffer_free(ib);
    }
    NSString *result = [NSString stringWithUTF8String:hoedown_buffer_cstr(ob)];
    hoedown_document_free(document);
    hoedown_buffer_free(ob);

    if (tocRenderer)
    {
        document = hoedown_document_new(
            tocRenderer, flags, kMPRendererNestingLevel);
        ob = hoedown_buffer_new(64);
        hoedown_document_render(
            document, ob, inputData.bytes, inputData.length);
        NSString *toc = [NSString stringWithUTF8String:hoedown_buffer_cstr(ob)];

        static NSRegularExpression *tocRegex = nil;
        static dispatch_once_t onceToken;
        dispatch_once(&onceToken, ^{
            NSString *pattern = @"<p.*?>\\s*\\[TOC\\]\\s*</p>";
            NSRegularExpressionOptions ops = NSRegularExpressionCaseInsensitive;
            tocRegex = [[NSRegularExpression alloc] initWithPattern:pattern
                                                            options:ops
                                                              error:NULL];
        });
        NSRange replaceRange = NSMakeRange(0, result.length);
        NSString *tocTemplate =
            [NSRegularExpression escapedTemplateForString:toc];
        result = [tocRegex stringByReplacingMatchesInString:result options:0
                                                      range:replaceRange
                                               withTemplate:tocTemplate];
        hoedown_document_free(document);
        hoedown_buffer_free(ob);
    }
    if (frontMatter)
        result = [NSString stringWithFormat:@"%@\n%@", frontMatter, result];
    result = MPHTMLWithGitHubAlertBlocks(result);
    
    return result;
}

NS_INLINE NSString *MPEscapeHTMLAttribute(NSString *value);
NS_INLINE NSString *MPEscapeHTMLText(NSString *value);
NS_INLINE NSString *MPPreviewContentSecurityPolicy(void);
NS_INLINE NSString *MPPreviewHeadTags(NSString *checkboxBridgeToken);

NS_INLINE NSString *MPGetHTML(
    NSString *title, NSString *headTags, NSString *body, NSArray *styles,
    MPAssetOption styleopt, NSArray *scripts, MPAssetOption scriptopt)
{
    NSMutableArray *styleTags = [NSMutableArray array];
    NSMutableArray *scriptTags = [NSMutableArray array];
    for (MPStyleSheet *style in styles)
    {
        NSString *s = [style htmlForOption:styleopt];
        if (s)
            [styleTags addObject:s];
    }
    for (MPScript *script in scripts)
    {
        NSString *s = [script htmlForOption:scriptopt];
        if (s)
            [scriptTags addObject:s];
    }

    MPPreferences *preferences = [MPPreferences sharedInstance];

    static NSString *f = nil;
    static dispatch_once_t token;
    dispatch_once(&token, ^{
        NSBundle *bundle = [NSBundle mainBundle];
        NSURL *url = [bundle URLForResource:preferences.htmlTemplateName
                              withExtension:@".handlebars"
                               subdirectory:@"Templates"];
        f = [NSString stringWithContentsOfURL:url
                                     encoding:NSUTF8StringEncoding error:NULL];
    });
    NSCAssert(f.length, @"Could not read template");

    NSString *titleTag = @"";
    if (title.length)
        titleTag = [NSString stringWithFormat:@"<title>%@</title>",
                    MPEscapeHTMLText(title)];

    NSDictionary *context = @{
        @"title": title ? title : @"",
        @"titleTag": titleTag ? titleTag : @"",
        @"headTags": headTags ? headTags : @"",
        @"styleTags": styleTags ? styleTags : @[],
        @"body": body ? body : @"",
        @"scriptTags": scriptTags ? scriptTags : @[],
    };
    NSString *html = [HBHandlebars renderTemplateString:f withContext:context
                                                  error:NULL];
    return html;
}

NS_INLINE BOOL MPAreNilableStringsEqual(NSString *s1, NSString *s2)
{
    // The == part takes care of cases where s1 and s2 are both nil.
    return ([s1 isEqualToString:s2] || s1 == s2);
}


@interface MPRenderer ()

@property (strong) NSMutableArray *currentLanguages;
@property (readonly) NSArray *baseStylesheets;
@property (readonly) NSArray *prismStylesheets;
@property (readonly) NSArray *prismScripts;
@property (readonly) NSArray *mathjaxScripts;
@property (readonly) NSArray *mermaidScripts;
@property (readonly) NSArray *graphvizScripts;
@property (readonly) NSArray *stylesheets;
@property (readonly) NSArray *scripts;
@property (copy) NSString *currentHtml;
@property (strong) NSOperationQueue *parseQueue;
@property int extensions;
@property BOOL smartypants;
@property BOOL TOC;
@property (copy) NSString *styleName;
@property BOOL frontMatter;
@property BOOL syntaxHighlighting;
@property BOOL mermaid;
@property BOOL graphviz;
@property MPCodeBlockAccessoryType codeBlockAccesory;
@property BOOL lineNumbers;
@property BOOL manualRender;
@property (copy) NSString *highlightingThemeName;
@property (nonatomic, copy, readwrite) NSString *checkboxBridgeToken;

// Issue #110: Cache-busting timestamps for local resources
@property (strong) NSMutableDictionary<NSString *, NSNumber *> *resourceTimestamps;

@end


NS_INLINE void add_to_languages(
    NSString *lang, NSMutableArray *languages, NSDictionary *languageMap)
{
    // Move language to root of dependencies.
    NSUInteger index = [languages indexOfObject:lang];
    if (index != NSNotFound)
        [languages removeObjectAtIndex:index];
    [languages insertObject:lang atIndex:0];

    // Add dependencies of this language.
    id require = languageMap[lang][@"require"];
    if ([require isKindOfClass:[NSString class]])
    {
        add_to_languages(require, languages, languageMap);
    }
    else if ([require isKindOfClass:[NSArray class]])
    {
        for (NSString *lang in require)
            add_to_languages(lang, languages, languageMap);
    }
    else if (require)
    {
        NSLog(@"Unknown Prism langauge requirement "
              @"%@ dropped for unknown format", require);
    }
}


NS_INLINE hoedown_buffer *language_addition(
    const hoedown_buffer *language, void *owner)
{
    MPRenderer *renderer = (__bridge MPRenderer *)owner;
    NSString *lang = [[NSString alloc] initWithBytes:language->data
                                              length:language->size
                                            encoding:NSUTF8StringEncoding];

    static NSDictionary *aliasMap = nil;
    static NSDictionary *languageMap = nil;
    static dispatch_once_t token;
    dispatch_once(&token, ^{
        NSBundle *bundle = [NSBundle mainBundle];
        NSURL *url = [bundle URLForResource:@"syntax_highlighting"
                              withExtension:@"json"];
        NSDictionary *info =
            [NSJSONSerialization JSONObjectWithFileAtURL:url options:0
                                                   error:NULL];

        aliasMap = info[@"aliases"];

        url = [bundle URLForResource:@"components" withExtension:@"js"
                        subdirectory:@"Prism"];
        NSString *code = [NSString stringWithContentsOfURL:url
                                                  encoding:NSUTF8StringEncoding
                                                     error:NULL];
        NSDictionary *comp = MPGetObjectFromJavaScript(code, @"components");
        languageMap = comp[@"languages"];
    });

    // Try to identify alias and point it to the "real" language name.
    hoedown_buffer *mapped = NULL;
    if ([aliasMap objectForKey:lang])
    {
        lang = [aliasMap objectForKey:lang];
        NSData *data = [lang dataUsingEncoding:NSUTF8StringEncoding];
        mapped = hoedown_buffer_new(64);
        hoedown_buffer_put(mapped, data.bytes, data.length);
    }

    // Walk dependencies to include all required scripts.
    add_to_languages(lang, renderer.currentLanguages, languageMap);
    
    return mapped;
}

NS_INLINE hoedown_renderer *MPCreateHTMLRenderer(MPRenderer *renderer, int tocLevel)
{
    int flags = renderer.rendererFlags;
    hoedown_renderer *htmlRenderer = hoedown_html_renderer_new(
        flags, tocLevel);
    htmlRenderer->blockcode = hoedown_patch_render_blockcode;
    htmlRenderer->listitem = hoedown_patch_render_listitem;
    htmlRenderer->header = hoedown_patch_render_header;
    if (flags & HOEDOWN_HTML_HIDE_HORIZONTAL_RULES)
        htmlRenderer->hrule = hoedown_patch_render_hrule_hidden;
    htmlRenderer->table_header = hoedown_patch_render_table_header;

    hoedown_html_renderer_state_extra *extra =
        hoedown_malloc(sizeof(hoedown_html_renderer_state_extra));
    extra->language_addition = language_addition;
    extra->owner = (__bridge void *)renderer;
    extra->checkbox_index = 0;
    extra->checkbox_states = NULL;

    ((hoedown_html_renderer_state *)htmlRenderer->opaque)->opaque = extra;
    return htmlRenderer;
}

NS_INLINE hoedown_renderer *MPCreateHTMLTOCRenderer(void)
{
    hoedown_renderer *tocRenderer =
        hoedown_html_toc_renderer_new(kMPRendererTOCLevel);
    tocRenderer->header = hoedown_patch_render_toc_header;
    return tocRenderer;
}

NS_INLINE void MPFreeHTMLRenderer(hoedown_renderer *htmlRenderer)
{
    hoedown_html_renderer_state_extra *extra =
        ((hoedown_html_renderer_state *)htmlRenderer->opaque)->opaque;
    if (extra)
        free(extra);
    hoedown_html_renderer_free(htmlRenderer);
}

NS_INLINE NSString *MPEscapeHTMLAttribute(NSString *value)
{
    if (!value.length)
        return @"";

    NSMutableString *escaped = [value mutableCopy];
    [escaped replaceOccurrencesOfString:@"&" withString:@"&amp;"
                                options:0 range:NSMakeRange(0, escaped.length)];
    [escaped replaceOccurrencesOfString:@"\"" withString:@"&quot;"
                                options:0 range:NSMakeRange(0, escaped.length)];
    [escaped replaceOccurrencesOfString:@"'" withString:@"&#39;"
                                options:0 range:NSMakeRange(0, escaped.length)];
    [escaped replaceOccurrencesOfString:@"<" withString:@"&lt;"
                                options:0 range:NSMakeRange(0, escaped.length)];
    [escaped replaceOccurrencesOfString:@">" withString:@"&gt;"
                                options:0 range:NSMakeRange(0, escaped.length)];
    return escaped;
}

NS_INLINE NSString *MPEscapeHTMLText(NSString *value)
{
    if (!value.length)
        return @"";

    NSMutableString *escaped = [value mutableCopy];
    [escaped replaceOccurrencesOfString:@"&" withString:@"&amp;"
                                options:0 range:NSMakeRange(0, escaped.length)];
    [escaped replaceOccurrencesOfString:@"<" withString:@"&lt;"
                                options:0 range:NSMakeRange(0, escaped.length)];
    [escaped replaceOccurrencesOfString:@">" withString:@"&gt;"
                                options:0 range:NSMakeRange(0, escaped.length)];
    return escaped;
}

/**
 * Origin of kMPMathJaxCDN as a CSP source expression, e.g.
 * "https://cdnjs.cloudflare.com".
 *
 * MathJax resolves its configuration, jax and fonts against the script
 * element's own src, so every one of them comes from this origin. Deriving the
 * source expression from the URL keeps the policy from drifting away from the
 * URL actually loaded when the CDN changes.
 */
NS_INLINE NSString *MPMathJaxCDNOrigin(void)
{
    NSURLComponents *cdn = [NSURLComponents componentsWithString:kMPMathJaxCDN];
    NSCAssert(cdn.scheme.length && cdn.host.length,
              @"kMPMathJaxCDN must carry a scheme and host");
    if (cdn.port)
    {
        return [NSString stringWithFormat:@"%@://%@:%@",
                                          cdn.scheme, cdn.host, cdn.port];
    }
    return [NSString stringWithFormat:@"%@://%@", cdn.scheme, cdn.host];
}

NS_INLINE NSString *MPPreviewContentSecurityPolicy(void)
{
    // MathJax 2.x relies on eval/new Function during startup, and bundled
    // preview libraries inject inline styles while rendering annotated output.
    //
    // Issue #341: img-src and media-src must keep data:, file:, http: and
    // https: allowed. Dropping any scheme silently breaks image rendering for
    // that source — the <img> container still lays out, but the bits never
    // load. MPImageRenderingTests pins this contract; update it deliberately
    // if you tighten the policy.
    //
    // font-src carries the MathJax origin for the same reason script-src does:
    // MathJax requests the TeX faces from it. MPDocument serves the bundled
    // faces from file:; the origin covers any face the bundle lacks, which
    // blocked would make the HTML-CSS output jax stall for its web-font timeout
    // and then fall back to bitmap image fonts.
    NSString *mathJax = MPMathJaxCDNOrigin();
    return [NSString stringWithFormat:
            @"default-src 'none'; "
            @"base-uri 'none'; "
            @"form-action 'none'; "
            @"object-src 'none'; "
            @"frame-src 'none'; "
            @"img-src data: file: http: https:; "
            @"media-src data: file: http: https:; "
            @"style-src 'self' 'unsafe-inline' file:; "
            @"font-src data: file: %@; "
            @"connect-src http: https:; "
            @"script-src 'self' file: %@ 'unsafe-eval'", mathJax, mathJax];
}

NS_INLINE NSString *MPPreviewHeadTags(NSString *checkboxBridgeToken)
{
    NSString *csp = MPEscapeHTMLAttribute(MPPreviewContentSecurityPolicy());
    NSString *checkboxToken = MPEscapeHTMLAttribute(checkboxBridgeToken);
    return [NSString stringWithFormat:
        @"<meta http-equiv=\"Content-Security-Policy\" content=\"%@\">\n"
         "<meta name=\"macdown-checkbox-token\" content=\"%@\">",
        csp, checkboxToken];
}


@implementation MPRenderer

- (instancetype)init
{
    self = [super init];
    if (!self)
        return nil;

    self.currentHtml = @"";
    self.currentLanguages = [NSMutableArray array];
    self.resourceTimestamps = [NSMutableDictionary dictionary];
    self.parseQueue = [[NSOperationQueue alloc] init];
    self.parseQueue.maxConcurrentOperationCount = 1; // Serial queue

    return self;
}

#pragma mark - Accessor

- (NSArray *)baseStylesheets
{
    NSString *defaultStyleName =
        MPStylePathForName([self.delegate rendererStyleName:self]);
    if (!defaultStyleName)
        return @[];
    NSURL *defaultStyle = [NSURL fileURLWithPath:defaultStyleName];
    NSMutableArray *stylesheets = [NSMutableArray array];
    [stylesheets addObject:[MPStyleSheet CSSWithURL:defaultStyle]];
    return stylesheets;
}

- (NSArray *)prismStylesheets
{
    NSString *name = [self.delegate rendererHighlightingThemeName:self];
    MPAsset *stylesheet =
        [MPStyleSheet CSSWithURL:MPHighlightingThemeURLForName(name)];

    NSMutableArray *stylesheets = [NSMutableArray arrayWithObject:stylesheet];

    if (self.rendererFlags & HOEDOWN_HTML_BLOCKCODE_LINE_NUMBERS)
    {
        NSURL *url = MPPrismPluginURL(@"line-numbers", @"css");
        [stylesheets addObject:[MPStyleSheet CSSWithURL:url]];
    }
    if ([self.delegate rendererCodeBlockAccesory:self]
        == MPCodeBlockAccessoryLanguageName)
    {
        NSURL *url = MPPrismPluginURL(@"show-language", @"css");
        [stylesheets addObject:[MPStyleSheet CSSWithURL:url]];
    }

    return stylesheets;
}

- (NSArray *)prismScripts
{
    NSBundle *bundle = [NSBundle mainBundle];
    NSURL *url = [bundle URLForResource:@"prism-core.min" withExtension:@"js"
                           subdirectory:kMPPrismScriptDirectory];
    MPAsset *script = [MPScript javaScriptWithURL:url];
    NSMutableArray *scripts = [NSMutableArray arrayWithObject:script];
    for (NSString *language in self.currentLanguages)
    {
        for (NSURL *url in MPPrismScriptURLsForLanguage(language))
            [scripts addObject:[MPScript javaScriptWithURL:url]];
    }

    if (self.rendererFlags & HOEDOWN_HTML_BLOCKCODE_LINE_NUMBERS)
    {
        NSURL *url = MPPrismPluginURL(@"line-numbers", @"js");
        [scripts addObject:[MPScript javaScriptWithURL:url]];
    }
    if ([self.delegate rendererCodeBlockAccesory:self]
        == MPCodeBlockAccessoryLanguageName)
    {
        NSURL *url = MPPrismPluginURL(@"show-language", @"js");
        [scripts addObject:[MPScript javaScriptWithURL:url]];
    }
    return scripts;
}

- (NSArray *)mathjaxScripts
{
    NSMutableArray *scripts = [NSMutableArray array];
    NSURL *url = [NSURL URLWithString:kMPMathJaxCDN];
    NSBundle *bundle = [NSBundle mainBundle];
    MPEmbeddedScript *script =
        [MPEmbeddedScript assetWithURL:[bundle URLForResource:@"init"
                                                withExtension:@"js"
                                                 subdirectory:@"MathJax"]
                               andType:kMPMathJaxConfigType];
    [scripts addObject:script];
    [scripts addObject:[MPScript javaScriptWithURL:url]];
    return scripts;
}

- (NSArray *)mermaidScripts
{
    // TODO
    NSMutableArray *scripts = [NSMutableArray array];

    {
        NSURL *url = MPExtensionURL(@"mermaid.min", @"js");
        [scripts addObject:[MPScript javaScriptWithURL:url]];
    }
    {
        NSURL *url = MPExtensionURL(@"mermaid.init", @"js");
        [scripts addObject:[MPScript javaScriptWithURL:url]];
    }
    
    return scripts;
}

- (NSArray *)graphvizScripts
{
    // TODO
    NSMutableArray *scripts = [NSMutableArray array];

    {
        NSURL *url = MPExtensionURL(@"viz", @"js");
        [scripts addObject:[MPScript javaScriptWithURL:url]];
    }
    {
        NSURL *url = MPExtensionURL(@"viz.init", @"js");
        [scripts addObject:[MPScript javaScriptWithURL:url]];
    }
    
    return scripts;
}

- (NSArray *)stylesheets
{
    id<MPRendererDelegate> delegate = self.delegate;

    NSMutableArray *stylesheets = [self.baseStylesheets mutableCopy];
    if ([delegate rendererHasSyntaxHighlighting:self])
    {
        [stylesheets addObjectsFromArray:self.prismStylesheets];
    }

    if ([delegate rendererCodeBlockAccesory:self] == MPCodeBlockAccessoryCustom)
    {
        NSURL *url = MPExtensionURL(@"show-information", @"css");
        [stylesheets addObject:[MPStyleSheet CSSWithURL:url]];
    }

    // Load print.css to ensure it overrides theme defaults for PDF export
    NSURL *printURL = MPExtensionURL(@"print", @"css");
    [stylesheets addObject:[MPStyleSheet CSSWithURL:printURL]];

    NSURL *alertsURL = MPExtensionURL(@"github-alerts", @"css");
    [stylesheets addObject:[MPStyleSheet CSSWithURL:alertsURL]];

    // Load export.css last for paragraph text wrapping in HTML exports and preview
    NSURL *exportURL = MPExtensionURL(@"export", @"css");
    [stylesheets addObject:[MPStyleSheet CSSWithURL:exportURL]];

    return stylesheets;
}

- (NSArray *)scripts
{
    id<MPRendererDelegate> d = self.delegate;
    NSMutableArray *scripts = [NSMutableArray array];
    if (self.rendererFlags & HOEDOWN_HTML_USE_TASK_LIST)
    {
        NSURL *url = MPExtensionURL(@"tasklist", @"js");
        [scripts addObject:[MPScript javaScriptWithURL:url]];
    }
    {
        NSURL *url = MPExtensionURL(@"table-resize", @"js");
        [scripts addObject:[MPScript javaScriptWithURL:url]];
    }
    if ([d rendererHasSyntaxHighlighting:self])
    {
        [scripts addObjectsFromArray:self.prismScripts];
    }
    // Mermaid and Graphviz render from the language-* class (always
    // emitted) via their own init scripts; they do not depend on Prism.
    // Keep them out of the syntax-highlighting gate so diagrams render
    // even when syntax highlighting is off (GitHub issue #533).
    if ([d rendererHasMermaid:self])
    {
        [scripts addObjectsFromArray:self.mermaidScripts];
    }
    if ([d rendererHasGraphviz:self])
    {
        [scripts addObjectsFromArray:self.graphvizScripts];
    }
    if ([d rendererHasMathJax:self])
        [scripts addObjectsFromArray:self.mathjaxScripts];
    return scripts;
}

#pragma mark - Public
    
- (void)parseAndRenderWithMaxDelay:(NSTimeInterval)maxDelay {
    [self.parseQueue cancelAllOperations];
    [self.parseQueue addOperationWithBlock:^{
        // Fetch the markdown (from the main thread)
        __block NSString *markdown;
        dispatch_sync(dispatch_get_main_queue(), ^{
            markdown = [[self.dataSource rendererMarkdown:self] copy];
        });

        // Parse in backgound
        [self parseMarkdown:markdown];
        
        // Wait until the preview has finished loading, or until maxDelay
        // has passed, whichever comes first.
        NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:maxDelay];
        NSTimeInterval remaining;
        while ((remaining = [deadline timeIntervalSinceNow]) > 0)
        {
            __block BOOL rendererIsLoading = NO;
            dispatch_sync(dispatch_get_main_queue(), ^{
                rendererIsLoading = [self.dataSource rendererLoading];
            });
            if (!rendererIsLoading)
                break;
            [NSThread sleepForTimeInterval:
                MIN(kMPRendererLoadingPollInterval, remaining)];
        }
        
        // Render on main thread
        dispatch_async(dispatch_get_main_queue(), ^{
            [self render];
        });
    }];
}

- (void)parseAndRenderNow
{
    [self parseAndRenderWithMaxDelay:0];
}

- (void)parseAndRenderLater
{
    [self parseAndRenderWithMaxDelay:0.5];
}

- (void)parseIfPreferencesChanged
{
    id<MPRendererDelegate> delegate = self.delegate;
    if ([delegate rendererExtensions:self] != self.extensions
            || [delegate rendererHasSmartyPants:self] != self.smartypants
            || [delegate rendererRendersTOC:self] != self.TOC
            || [delegate rendererDetectsFrontMatter:self] != self.frontMatter)
    {
        [self parseMarkdown:[self.dataSource rendererMarkdown:self]];
    }
}

- (void)parseMarkdown:(NSString *)markdown {
    [self.currentLanguages removeAllObjects];

    id<MPRendererDelegate> delegate = self.delegate;
    int extensions = [delegate rendererExtensions:self];
    BOOL smartypants = [delegate rendererHasSmartyPants:self];
    BOOL hasFrontMatter = [delegate rendererDetectsFrontMatter:self];
    BOOL hasTOC = [delegate rendererRendersTOC:self];
    
    if (hasFrontMatter)
    {
        NSUInteger offset = 0;
        [markdown frontMatter:&offset];
        markdown = [markdown substringFromIndex:offset];
    }
    int tocLevel = hasTOC ? kMPRendererTOCLevel : 0;
    hoedown_renderer *htmlRenderer = MPCreateHTMLRenderer(self, tocLevel);
    hoedown_renderer *tocRenderer = NULL;
    if (hasTOC)
    tocRenderer = MPCreateHTMLTOCRenderer();
    self.currentHtml = MPHTMLFromMarkdown(
                                          markdown, extensions, smartypants, nil,
                                          htmlRenderer, tocRenderer);
    if (tocRenderer)
    hoedown_html_renderer_free(tocRenderer);
    MPFreeHTMLRenderer(htmlRenderer);
    
    self.extensions = extensions;
    self.smartypants = smartypants;
    self.TOC = hasTOC;
    self.frontMatter = hasFrontMatter;
}

- (NSString *)checkboxProbeHTMLForMarkdown:(NSString *)markdown
                                    states:(NSString **)states
{
    id<MPRendererDelegate> delegate = self.delegate;
    if ([delegate rendererDetectsFrontMatter:self])
    {
        NSUInteger offset = 0;
        [markdown frontMatter:&offset];
        markdown = [markdown substringFromIndex:offset];
    }

    hoedown_renderer *htmlRenderer = MPCreateHTMLRenderer(self, 0);
    hoedown_html_renderer_state *state = htmlRenderer->opaque;
    hoedown_html_renderer_state_extra *extra = state->opaque;
    state->flags |= HOEDOWN_HTML_USE_TASK_LIST;
    // Without this the block code callback adds to currentLanguages, which
    // a parse on the queue may be using.
    extra->language_addition = NULL;
    extra->checkbox_states = hoedown_buffer_new(16);

    // No TOC and no SmartyPants: both are made from this same parse, and
    // neither changes which list items are checkboxes.
    NSString *html = MPHTMLFromMarkdown(
        markdown, [delegate rendererExtensions:self], NO, nil,
        htmlRenderer, NULL);
    if (states)
    {
        *states = [[NSString alloc]
            initWithBytes:extra->checkbox_states->data
                   length:extra->checkbox_states->size
                 encoding:NSASCIIStringEncoding];
    }

    hoedown_buffer_free(extra->checkbox_states);
    MPFreeHTMLRenderer(htmlRenderer);
    return html;
}

- (void)renderIfPreferencesChanged
{
    BOOL changed = NO;
    id<MPRendererDelegate> d = self.delegate;
    if ([d rendererHasSyntaxHighlighting:self] != self.syntaxHighlighting)
        changed = YES;
    else if ([d rendererHasMermaid:self] != self.mermaid)
        changed = YES;
    else if ([d rendererHasGraphviz:self] != self.graphviz)
        changed = YES;
    else if (!MPAreNilableStringsEqual(
            [d rendererHighlightingThemeName:self], self.highlightingThemeName))
        changed = YES;
    else if (!MPAreNilableStringsEqual(
            [d rendererStyleName:self], self.styleName))
        changed = YES;
    else if ([d rendererCodeBlockAccesory:self] != self.codeBlockAccesory)
        changed = YES;

    if (changed)
        [self render];
}

- (void)render
{
    id<MPRendererDelegate> delegate = self.delegate;

    NSString *body = self.currentHtml;
    NSString *previewBody = body ?: @"";

    NSString *title = [self.dataSource rendererHTMLTitle:self];
    if (!self.checkboxBridgeToken.length)
        self.checkboxBridgeToken = NSUUID.UUID.UUIDString;
    NSString *headTags = MPPreviewHeadTags(self.checkboxBridgeToken);
    NSString *html = MPGetHTML(
        title, headTags, previewBody,
        self.stylesheets, MPAssetFullLink,
        self.scripts, MPAssetFullLink);

    // Issue #110 / #318: Apply cache-busting version stamps to local resource
    // URLs. Run this over the full document — not just the <body> — so that
    // edited style/theme CSS <link> tags in <head> also get a fresh URL that
    // the legacy WebView cannot serve from its by-URL resource cache. Only
    // paths with a recorded timestamp are stamped; bundled CSS and other
    // untracked resources pass through unchanged.
    if (self.resourceTimestamps.count > 0)
    {
        NSURL *baseURL = nil;
        if ([delegate respondsToSelector:@selector(rendererBaseURL:)])
            baseURL = [delegate rendererBaseURL:self];
        if (baseURL)
            html = MPApplyCacheBusting(html, self.resourceTimestamps, baseURL);
    }

    [delegate renderer:self didProduceHTMLOutput:html];

    self.styleName = [delegate rendererStyleName:self];
    self.syntaxHighlighting = [delegate rendererHasSyntaxHighlighting:self];
    self.mermaid = [delegate rendererHasMermaid:self];
    self.graphviz = [delegate rendererHasGraphviz:self];
    self.highlightingThemeName = [delegate rendererHighlightingThemeName:self];
    self.codeBlockAccesory = [delegate rendererCodeBlockAccesory:self];
}

#pragma mark - Resource Cache-Busting (Issue #110)

- (void)setTimestamp:(NSTimeInterval)timestamp forResourcePath:(NSString *)path
{
    if (path)
        self.resourceTimestamps[path] = @(timestamp);
}

- (NSTimeInterval)bumpTimestampForResourcePath:(NSString *)path
{
    // A timestamp reaches the URL as whole seconds, so a second one recorded
    // in the same second would leave the URL, and the cached resource, as
    // they were.
    NSTimeInterval timestamp = floor([[NSDate date] timeIntervalSince1970]);
    NSNumber *previous = path ? self.resourceTimestamps[path] : nil;
    if (previous && timestamp <= floor(previous.doubleValue))
        timestamp = floor(previous.doubleValue) + 1;
    [self setTimestamp:timestamp forResourcePath:path];
    return timestamp;
}

- (void)clearResourceTimestamps
{
    [self.resourceTimestamps removeAllObjects];
}

- (NSString *)HTMLForExportWithStyles:(BOOL)withStyles
                         highlighting:(BOOL)withHighlighting
{
    MPAssetOption stylesOption = MPAssetNone;
    MPAssetOption scriptsOption = MPAssetNone;
    NSMutableArray *styles = [NSMutableArray array];
    NSMutableArray *scripts = [NSMutableArray array];

    if (withStyles)
    {
        stylesOption = MPAssetEmbedded;
        [styles addObjectsFromArray:self.baseStylesheets];
    }
    if (withHighlighting)
    {
        stylesOption = MPAssetEmbedded;
        scriptsOption = MPAssetEmbedded;
        [styles addObjectsFromArray:self.prismStylesheets];
        [scripts addObjectsFromArray:self.prismScripts];
    }
    // Mermaid and Graphviz render from the language-* class (always
    // emitted) via their own init scripts; they do not depend on Prism.
    // Keep them out of the highlighting gate so diagrams export even
    // when syntax highlighting is off (GitHub issue #541).
    if ([self.delegate rendererHasMermaid:self])
    {
        scriptsOption = MPAssetEmbedded;
        [scripts addObjectsFromArray:self.mermaidScripts];
    }
    if ([self.delegate rendererHasGraphviz:self])
    {
        scriptsOption = MPAssetEmbedded;
        [scripts addObjectsFromArray:self.graphvizScripts];
    }
    if ([self.delegate rendererHasMathJax:self])
    {
        scriptsOption = MPAssetEmbedded;
        [scripts addObjectsFromArray:self.mathjaxScripts];
    }

    // Add export.css LAST for paragraph text wrapping in HTML exports
    // Must be after all other stylesheets to ensure proper cascade order
    if (withStyles)
    {
        NSURL *alertsURL = MPExtensionURL(@"github-alerts", @"css");
        [styles addObject:[MPStyleSheet CSSWithURL:alertsURL]];

        NSURL *exportURL = MPExtensionURL(@"export", @"css");
        [styles addObject:[MPStyleSheet CSSWithURL:exportURL]];
    }

    NSString *title = [self.dataSource rendererHTMLTitle:self];
    if (!title)
        title = @"";
    NSString *html = MPGetHTML(
        title, nil, self.currentHtml, styles, stylesOption, scripts,
        scriptsOption);
    return html;
}

@end
