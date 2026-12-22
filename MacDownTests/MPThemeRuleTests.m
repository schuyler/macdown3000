//
//  MPThemeRuleTests.m
//  MacDownTests
//
//  The bundled GitHub2.css draws a horizontal rule as a solid bar, measured
//  from its computed style in a hosted legacy WebView.
//
//  Related to #521
//

#import <XCTest/XCTest.h>
#import <WebKit/WebKit.h>

@interface MPThemeRuleTests : XCTestCase
@property (nonatomic, strong) NSWindow *window;
@property (nonatomic, strong) WebView *webView;
@end


@implementation MPThemeRuleTests

- (void)tearDown
{
    [self.window close];
    self.webView = nil;
    self.window = nil;
    [super tearDown];
}

- (NSDictionary *)computedRuleStyleWithTheme:(NSString *)theme
{
    NSURL *themeURL = [[NSBundle mainBundle] URLForResource:theme
                                              withExtension:@"css"
                                               subdirectory:@"Styles"];
    XCTAssertNotNil(themeURL, @"The bundled %@.css is missing", theme);

    self.window = [[NSWindow alloc]
        initWithContentRect:NSMakeRect(0, 0, 720, 400)
                  styleMask:NSWindowStyleMaskBorderless
                    backing:NSBackingStoreBuffered defer:NO];
    self.window.releasedWhenClosed = NO;  // ARC owns the window.
    self.webView = [[WebView alloc] initWithFrame:NSMakeRect(0, 0, 720, 400)];
    self.window.contentView = self.webView;

    NSString *html = [NSString stringWithFormat:
        @"<!DOCTYPE html><html><head><meta charset=\"utf-8\">"
         "<link rel=\"stylesheet\" href=\"%@\"></head>"
         "<body><p>Above</p><hr><p>Below</p></body></html>",
        themeURL.absoluteString];
    [self.webView.mainFrame loadHTMLString:html baseURL:nil];

    NSString *script =
        @"(function () {"
         "  if (document.readyState !== 'complete' ||"
         "      document.styleSheets.length === 0) return '';"
         "  var s = getComputedStyle(document.querySelector('hr'));"
         "  return JSON.stringify({"
         "    image: s.backgroundImage, color: s.backgroundColor,"
         "    height: document.querySelector('hr')"
         "              .getBoundingClientRect().height"
         "  });"
         "})()";
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:10.0];
    NSString *json = @"";
    while (json.length == 0 && deadline.timeIntervalSinceNow > 0)
    {
        [[NSRunLoop currentRunLoop]
            runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
        if (!self.webView.isLoading)
            json = [self.webView stringByEvaluatingJavaScriptFromString:script];
    }
    NSDictionary *style = [NSJSONSerialization
        JSONObjectWithData:[json dataUsingEncoding:NSUTF8StringEncoding]
                   options:0 error:NULL];
    XCTAssertNotNil(style, @"The page did not load: %@", json);
    return style;
}

- (void)testGitHub2DrawsHorizontalRuleAsSolidBar
{
    NSDictionary *style = [self computedRuleStyleWithTheme:@"GitHub2"];
    XCTAssertEqualObjects(style[@"image"], @"none",
                          @"The rule must not be a tiled image");
    XCTAssertEqualObjects(style[@"color"], @"rgb(209, 217, 224)",
                          @"The rule must be filled with #d1d9e0");
    XCTAssertGreaterThanOrEqual([style[@"height"] doubleValue], 3.0,
                                @"The rule must be a visible bar");
}

@end
