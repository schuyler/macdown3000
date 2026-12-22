//
//  MPInsertCodeBlockTests.m
//  MacDownTests
//
//  Tests for the Insert Code Block command (Issue #484): the pure insertion
//  helper and the undoable action.
//

#import <XCTest/XCTest.h>
#import "MPDocument.h"
#import "MPDocumentWindowTestSupport.h"
#import "MPEditorView.h"

@interface MPDocument (InsertCodeBlockTesting)
@property (weak) MPEditorView *editor;
- (IBAction)insertCodeBlock:(id)sender;
@end

@interface MPInsertCodeBlockTests : XCTestCase
@end

@implementation MPInsertCodeBlockTests

// Applies the helper once; returns the resulting document, or nil if the
// helper does not exist yet.
- (NSString *)applyToContent:(NSString *)content
                   selection:(NSRange)selection
                    caretOut:(NSUInteger *)caretOut
{
    SEL selector = NSSelectorFromString(
        @"codeBlockInsertionForContent:selectedRange:replacementRange:caretLocation:");
    if (![MPDocument respondsToSelector:selector])
    {
        XCTFail(@"+codeBlockInsertionForContent:selectedRange:replacementRange:"
                @"caretLocation: does not exist");
        return nil;
    }
    NSRange replacement = NSMakeRange(0, 0);
    NSUInteger caret = 0;
    NSString *(*send)(id, SEL, NSString *, NSRange, NSRange *, NSUInteger *) =
        (NSString *(*)(id, SEL, NSString *, NSRange, NSRange *, NSUInteger *))
            [MPDocument methodForSelector:selector];
    NSString *inserted = send([MPDocument class], selector, content, selection,
                              &replacement, &caret);
    XCTAssertNotNil(inserted);
    XCTAssertLessThanOrEqual(NSMaxRange(replacement), content.length);
    NSString *result = [content stringByReplacingCharactersInRange:replacement
                                                        withString:inserted];
    if (caretOut)
        *caretOut = caret;
    return result;
}

- (void)testEmptySelectionInsertsEmptyFenceWithCaretAfterOpeningFence
{
    NSUInteger caret = 0;
    NSString *result = [self applyToContent:@"aaa\nbbb"
                                  selection:NSMakeRange(1, 0)
                                   caretOut:&caret];
    XCTAssertEqualObjects(result, @"aaa\n\n```\n```\n\nbbb");
    XCTAssertEqual(caret, 8u, @"caret should be right after the opening fence");
}

- (void)testSelectionWrapsSelectedLinesVerbatim
{
    // Mid-"bbb" to the start of "ddd".
    NSString *content = @"aaa\nbbb\nccc\nddd";
    NSString *result = [self applyToContent:content
                                  selection:NSMakeRange(5, 7)
                                   caretOut:NULL];
    XCTAssertEqualObjects(result, @"aaa\n\n```\nbbb\nccc\n```\n\nddd");
}

- (void)testBlockIsSeparatedByBlankLines
{
    NSString *result = [self applyToContent:@"aaa\nbbb\nccc"
                                  selection:NSMakeRange(5, 1)
                                   caretOut:NULL];
    XCTAssertEqualObjects(result, @"aaa\n\n```\nbbb\n```\n\nccc");
}

- (void)testUndoRestoresText
{
    MPDocument *document = [[MPDocument alloc] init];
    XCTSkipUnless(MPLoadDocumentWindow(document),
                  @"no document window can be loaded here");
    __block BOOL ready = NO;
    [[NSOperationQueue mainQueue] addOperationWithBlock:^{ ready = YES; }];
    MPRunLoopUntil(10.0, ^BOOL{ return ready; });
    document.undoManager.groupsByEvent = NO;

    NSString *original = @"aaa\nbbb\nccc";
    MPEditorView *editor = document.editor;
    editor.string = original;
    editor.selectedRange = NSMakeRange(5, 1);

    XCTAssertTrue([document respondsToSelector:@selector(insertCodeBlock:)],
                  @"-insertCodeBlock: does not exist");
    NSUndoManager *undoManager = document.undoManager;
    [undoManager beginUndoGrouping];
    if ([document respondsToSelector:@selector(insertCodeBlock:)])
        [document insertCodeBlock:nil];
    [undoManager endUndoGrouping];
    XCTAssertEqualObjects(editor.string, @"aaa\n\n```\nbbb\n```\n\nccc",
                          @"the command should wrap the line in a padded fence");
    XCTAssertEqual(editor.selectedRange.location, 8u);
    XCTAssertEqual(editor.selectedRange.length, 0u);

    [undoManager undo];
    XCTAssertEqualObjects(editor.string, original);
}

@end
