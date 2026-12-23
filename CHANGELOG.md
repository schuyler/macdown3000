# Changelog

<!-- rc-temp -->
## [3000.0.10-rc.1] - 2026-12-22

This release adds Insert Table and Insert Code Block to the Format menu, an app appearance setting with paired light and dark themes, separate count modes for selected text and the whole document, and nine community theme palettes. It fixes a large batch of editor, preview, reload, task-checkbox, command-line and preprocessing bugs, requires a space after `#` in ATX headings, and bounds YAML alias expansion in front matter.

### Added

- Add Insert Table and Insert Code Block to the Format menu. Insert Code Block inserts an empty fenced block with the caret where the language name goes, or wraps the selected lines in a fence; it is also a toolbar item, available through Customize Toolbar. Each item is hidden while its Markdown extension (Tables, Fenced code) is off (#486, #484, PR #789)
- Add an Appearance setting in Settings > General (System, Light or Dark) that sets the app's appearance independently of macOS, and a "Use separate themes for light and dark appearance" option that pairs the editor theme and preview style with the appearance and switches them live. The dark pair defaults to GitHub Dark Default+ and Github2 (dark). Quick Look previews use the paired preview style too, following macOS's appearance (#576, #292, PR #426, PR #791) -- thanks @yusufm for the contribution! thanks @mdaeron and @schmonz for the reports! thanks @Mushy-Snugglebites-badonkadonk for the Quick Look request!
- Remember the editor's count mode (words, characters, characters without spaces) separately for selected text and the whole document (#531, PR #790) -- thanks @Telamonster for the request!
- Add nine community theme palettes: Dracula, Nord, Gruvbox Dark, Gruvbox Light, One Dark, One Light, Night Owl, VS Code Dark Plus and a11y Dark. Each has an editor theme and its `+` variant, a preview style and a Prism code-highlighting theme, converted by Markus Feilen from PrismJS/prism-themes, with their MIT license notices bundled alongside (#768, PR #605) -- thanks @zydon69 for the contribution!

### Changed

- Read the stock editor themes from the app bundle instead of copying them into Application Support, so theme fixes in an update reach existing users. At launch, a copy in Application Support that matches a shipped version of a stock theme is removed; edited and user-added themes are kept, and a user theme with a stock theme's name takes its place. The help explains how to add a theme and override a stock one (#777, PR #781)
- Draw horizontal rules in the GitHub2 style as a solid grey bar, as github.com does, instead of a strip of faint diagonal hatching (#521, PR #780) -- thanks @traven33 for the report!
- Require a space or tab after the `#`s of an ATX heading, as CommonMark does, in the preview, exports, print, the table of contents, Quick Look and the editor's highlighting. `#198` and `#hashtag` at the start of a line stay text, a wrapped paragraph line starting with one no longer splits the paragraph, and seven or more `#`s are text. Documents that write `#Heading` without a space now render that line as text (PR #725, PR #726) -- thanks @chrisbloom7 for the contribution!
- Use the expanded toolbar style for document windows, so the toolbar sits on its own row below the title (PR #740) -- thanks @blech for the contribution!

### Fixed

- Fix preview math typesetting digits and operators in macOS's STIX fonts, which look like body text. MathJax now uses its TeX web fonts, served from the app bundle, so they load without a web-font timeout or the pixelated image-font fallback (PR #574) -- thanks @Daria-E for the contribution!
- Fix clicking a task list checkbox in the preview changing a different task, or none, when the document had task items in a blockquote, task-like lines in indented code, HTML blocks, nested fences or front matter, or some nested lists. A click now changes the line the checkbox was rendered from, or nothing. Each render numbers its own checkboxes, so documents rendering at the same moment no longer disturb each other's numbering (#703, #704, PR #705, PR #707) -- thanks @jbkjr for the reports and the contributions!
- Make a checkbox click in the preview an undoable edit that marks the document edited, also with the editor pane hidden. Closing the document now asks to save it, and an external change to the file is no longer reloaded over it without a prompt (#702, PR #706) -- thanks @jbkjr for the report and the contribution!
- Fix Undo and Redo after a file changed by another application is reloaded replaying edits against the replaced text, which raised an exception or edited the reloaded text at the wrong place. A reload that changes the text starts a fresh undo history (#683, PR #684) -- thanks @jbkjr for the report and the contribution!
- Explain in a sheet when a file rewritten by another application in an encoding other than UTF-8 can't be reloaded, instead of silently keeping the old text. The document keeps its text and edit state, and a later save still warns that the file changed. Opening a file that isn't valid UTF-8 reports an encoding error (#716, PR #713)
- Fix the preview stopping updating while a full reload is held up by a slow or unreachable image: typing reached the editor and never the preview. A deferred render now goes ahead as soon as the page has been parsed (#765, PR #770)
- Fix the preview's scroll position and zoom not being restored, and window drawing not being re-enabled, after a full load when a render replaced the page while MathJax was still typesetting. A frame inside the preview finishing its load no longer disables window drawing or replaces MathJax's listener (#771, PR #784)
- Fix the renderer busy-waiting, with a call to the main queue on every turn, while the preview was loading, and holding every render until that load ended. It now waits for the load at most its delay, polling every 10 ms (#691, PR #692) -- thanks @jbkjr for the report and the contribution!
- Fix reopening a document showing an older version of a local image that changed while it was closed, and the first edit after opening or saving a document reloading the whole preview. Local images and stylesheets stay watched across saves, so changing one after a save updates the preview without an edit (#700, PR #701, PR #776) -- thanks @jbkjr for the report and the contribution!
- Keep a local image or stylesheet URL's own query and fragment when MacDown adds its cache-busting stamp, and handle URLs containing apostrophes, `&`, spaces, non-ASCII characters or a stray `%` (PR #613) -- thanks @zydon69 for the contribution!
- Leave fenced code as written: lines that look like list items or fences (diffs, YAML) no longer gain a blank line above them, and lines like `[id]:x` no longer vanish from fenced code. With footnotes on, a footnote reference followed by a reference link (`Text[^1] [link]`) keeps the link's text (#699, #742, #743, PR #775) -- thanks @jbkjr for the report!
- Add the zero-width space that keeps fenced code from being read as a reference definition only to lines that could be one, instead of after every `]: ` (for example `if a[0]: x`), where it travelled with copied code (#697, PR #698) -- thanks @jbkjr for the report and the contribution!
- Fix a literal `[]` appearing after bracketed text followed by another bracket, such as a task item that starts with a link, `[WIP] [Fix the bug](…)` or consecutive footnote references (#695, PR #696) -- thanks @jbkjr for the report and the contribution!
- Fix headings containing `$` followed by a digit, or `\`, being mangled in the table of contents (#693, PR #694) -- thanks @jbkjr for the report and the contribution!
- Fix the Ordered List, Unordered List and Blockquote toggles: toggling off removes the existing marker (including `12. `, an empty marker or one followed by extra spaces or a tab) instead of adding a second one, and toggling on or off over a selection with empty lines keeps the whole block selected (#748, #750, PR #713, PR #774) -- thanks @zydon69 for the contribution!
- Keep the selection on the same text when indenting, unindenting or changing a heading level, including across empty lines; unindenting clears whitespace-only lines. Deleting a matching pair, indentation spaces or an empty list item is undoable and respects the editor's change handling. Numbered-list continuation stops at the largest number instead of wrapping to a negative one. Pasting a URL over a selection keeps the selected Markdown as typed and percent-encodes parentheses in the link. Scrolling past the end no longer adds padding on every update, and typing after a zoom no longer brings back the previous font size (PR #612) -- thanks @zydon69 for the contribution!
- Fix footnote highlighting in the editor following the opposite of the footnotes preference; make Underline insert `<u>…</u>` when the underline extension is off (it inserts `_…_` only when the extension makes that an underline); make Smart Home work on lines whose glyph and character counts differ, such as Tamil; and make Backspace with a selection delete only the selection, even when it starts at the closer of a matching pair (PR #713) -- thanks @zydon69 for the contribution!
- Commit a pending input-method composition (for example Japanese or Chinese text not yet confirmed) before a formatting command, indent or unindent, Insert Table, Insert New Paragraph or a paste edits the text, so the command works on the committed text. Saving with "Ensure newline at end of file" on no longer commits the composition mid-typing (#676, PR #677) -- thanks @jbkjr for the report and the contribution!
- Keep document contents through reads, saves and external reloads: text set before the editor loads is kept and saved; an external replacement is detected even when its modification date is unchanged or older; file events from a closed document or a previous Save As location are ignored. Help and Contributing open from a private copy and reuse an open copy, including one restored at launch; pasted images are written to unique temporary files; creating a linked file never overwrites an existing file (PR #609) -- thanks @zydon69 for the contribution!
- Fix the `macdown` command-line tool hanging when it inherits an open standard input (for example when run from Node, Python or ssh) with file arguments: it reads standard input only when given no paths or an explicit `-`. Requests go through a locked private queue that the app drains on activation, so the app no longer adds an Untitled window when the tool opens files, and a corrupt queue is set aside and reported once. `macdown 'what?.md'` opens `what?.md`, and empty arguments are skipped (PR #620, PR #713) -- thanks @zydon69 for the contribution!
- Read the legacy MacDown preferences on a background queue without blocking launch. Only the old app's own settings are imported, settings already chosen are never overwritten, and a failed or timed-out read imports nothing (PR #611, PR #713) -- thanks @zydon69 for the contribution!
- Align scroll sync's editor and preview reference points exactly, so a heading found in only one pane no longer shifts every later heading in a large document. Synced scroll positions stay within the scrollable range, and an image that shares its paragraph with text counts as part of that paragraph (PR #618) -- thanks @zydon69 for the contribution!
- Fix an untitled document's Save or Export name coming from a front-matter `title` that isn't a string, and a crash on a recursive YAML anchor there (PR #713) -- thanks @zydon69 for the contribution!
- Fix a hand-written HTML table whose body rows have more cells than its header row collapsing its extra columns to zero width once a column is dragged (#729, PR #782)
- Fix a print started with a completion delegate (as AppKit's print paths for Apple events do) never reporting back to its caller and crashing when it finished. ⌘P and Export PDF were not affected (#687, PR #688) -- thanks @jbkjr for the report and the contribution!
- Handle shared-preference change notifications on the main thread when macOS delivers them on another one, so the document no longer touches its views off the main thread (#760, PR #762)

### Security

- Bound YAML alias expansion, nesting depth and scalar size in front matter, so a small document can't expand without limit, and require the closing front-matter delimiter to end its line (PR #607) -- thanks @zydon69 for the contribution!

### Infrastructure

- Build with Xcode 27 (macOS 12.0 deployment target on the macOS 27 SDK only; release builds still target 11.0), and generate the PEG highlighter parser in a build phase instead of a separate `make` step (PR #680) -- thanks @gkester for the contribution!
- Build with the committed `GitHub-2020.css` instead of regenerating it, which failed builds without `node_modules` (#643) -- thanks @zydon69 for the diagnosis!
- Refresh the Git version header on every build and escape version literals; report failed and empty runs in the stall diagnostic; restore golden-fixture regeneration state after failures (PR #641, PR #642, PR #645) -- thanks @zydon69 for the contributions!
- Publish a Sparkle appcast item at every RC cut and verify its signature (#746, PR #755) -- thanks @devious507 for the report!
- Read the appcast's minimum macOS version from the release tag (#753, PR #773)
- Run smoke and UI tests on pull requests that change UI tests; unsandbox the UI-test runner (PR #751, PR #766)
- Quit the app the release launch smoke test starts, so leftover instances no longer take the command-line tool UI tests' requests (PR #795)
- New UI tests for the command-line tool (including that it opens files without an Untitled window), undo with a hidden editor, external-change prompts, Help reuse and indent selections (#757, PR #752, PR #758, PR #766, PR #794)
- Fix flaky or environment-dependent tests: Quick Look completion timeout, Help reuse, marked-text setup, bundled editor themes, a render-deferral test that loaded a cached MathJax (#747, #756, #761, #712, PR #754, PR #759, PR #763, PR #772, PR #793)
- Bump cocoapods to 1.17.0, rexml to 3.4.8, sass to 1.109.0, @primer/css to 22.3.4 and @primer/primitives to 11.10.1 (PR #517, PR #737, PR #745, PR #738, PR #673, PR #739, PR #733)
<!-- /rc-temp -->

## [3000.0.9] - 2026-12-20

This release adds a preference to hide horizontal rules, the `[-]` indeterminate task state, and Danish and Finnish preference-pane translations. It fixes a batch of preview, table-layout, print and export, Mermaid, split-pane, undo, document-restore and localization-layout bugs, and tightens preview navigation and several file-handling paths.

### Added

- Add a "Hide horizontal rules" preference in Settings > Rendering that suppresses `<hr>` output in the preview, HTML export, copy-as-HTML and Quick Look; off by default. Also fixes the Rendering pane's "Syntax highlighted" row overlapping the CSS popup (#560, #579, #631) -- thanks @macnotes for the report and the contribution! thanks @DominikDeak for the report!
- Support the `[-]` indeterminate task list state, rendered as a dash checkbox; clicking it in the preview resolves it to `[x]` (#591) -- thanks @AlexanderWillner for the contribution!
- Give the Insert Table toolbar button its own grid icon, distinct from Unordered List (#497, #652)
- Add Danish (`da`) and Finnish (`fi`) translations for the five preference panes (#654, #665)

### Changed

- Remember editor pane visibility across new windows: View > Hide/Restore Editor Pane now updates the "Start in preview mode" preference (#407, #630) -- thanks @taotao365s for the report! thanks @leevi2010-cursor for the contribution!
- Upgrade Mermaid to 11.17.2 so ER-diagram relationship labels are readable (#625) -- thanks @scizo for the contribution!
- The current president of the Russian Federation stated in June 2025 that "I have said many times that I consider the Russian and Ukrainian peoples to be one people". We do not believe that the Ukrainian people would agree, but we assume that Russian-speaking users of MacDown 3000 won't mind us replacing the Russian language support with the Ukrainian version. Slava Ukraini. (#640)
- Fill missing localized strings and translate entries that were still English across the preference panes, menus and dialogs, and align submenu titles with their parent menu items (#639, #653, #662, #638, #651, #664, #666)

### Fixed

- Fix fenced code blocks staying unhighlighted when the first preview render is empty: the preview now reloads fully when its head or scripts change (#594, #601) -- thanks @pudonghot for the report and the contribution!
- Fix "Render newline literally" (and the task-list, line-number, code-information and hide-rule flags) not applying to a newly opened document until an unrelated preference changed (#21, #650) -- thanks @sgon00 for the report!
- Fix Mermaid flowchart node labels being clipped when the preview is zoomed below 100% (#35, #657) -- thanks @besi and @rcuisnier for the report!
- Fix a reopened never-saved document reporting no text and no unsaved changes before its editor exists, so it no longer saves empty (#586, #656) -- thanks @fpservant for the report!
- Fix "Restore Editor Pane" never appearing, and the pane staying hidden, after a split pane was collapsed by a divider drag or a restored layout (#649, #658) -- thanks @rjoz for the report!
- Give GitHub-theme headings a line height proportional to their size so wrapped heading lines no longer collide (#575, #634) -- thanks @richb-hanover for the report! thanks @zydon69 for the contribution!
- Fix the GitHub-2020 preview style rendering with no paragraph spacing, invisible horizontal rules, uncoloured table and blockquote borders, and black code and blockquote text, by declaring the Primer color and spacing tokens the stylesheet references; tables in that style now size to their content (#633, #637)
- Fix preference-pane checkbox titles clipping in French and Italian by giving each pane 3% width slack, and fix the General pane's last Behavior row overlapping the row above it (#530, #397, #579, #663, #667) -- thanks @rcuisnier for the report!
- Fix an exception when importing malformed `.textClipping` files, and validate empty pasteboard input (#603, #606) -- thanks @zydon69 for the report and the contribution!
- Fix Mermaid renders requested while another render is in progress being dropped, and show render errors as text; the Graphviz and Mermaid checkboxes in Settings > Rendering are no longer disabled when syntax highlighting is off (#616) -- thanks @zydon69 for the contribution!
- Fix terminal launcher installation and removal failing on filesystem errors, existing links and invalid target paths (#614) -- thanks @zydon69 for the contribution!
- Fix a hang in Homebrew detection when the subprocess writes more output than the pipe buffer holds (#621) -- thanks @zydon69 for the contribution!
- Ignore Return on directories with Markdown-like names in the folder sidebar (#615) -- thanks @zydon69 for the contribution!
- Correct several localized labels and the plural rules for the word/character counters in Czech, Ukrainian and Slovak (#636) -- thanks @zydon69 for the contribution!
- Fix preview tables collapsing to near-zero-width columns on older macOS versions, and tables running past the edge of the preview pane without wrapping their cells. Tables now fit the pane and wrap, and a dragged column can be made narrower than its content without changing the other columns or the printed layout (#710, #682, #711, #727, #730, #722, #734) -- thanks @Anderl-LL and @RayBB for the reports!
- Fix Undo, Redo and "Ensure newline at end of file on save" doing nothing while the editor pane is hidden (#708, #685, #709, #686) -- thanks @jbkjr for the reports and the contributions!
- Fix Print, Export PDF, Export HTML and Copy HTML doing nothing while the preview pane is hidden or Manual Render is on. With MathJax on, they now wait until the math is typeset (#689, #690) -- thanks @jbkjr for the report and the contribution!

### Security

- Resolve symlinks in the final path component when checking whether a preview navigation stays within the document's folder (#610) -- thanks @zydon69 for the contribution!

### Known Issues

- A table with dragged column widths that re-renders while it is not laid out (for example inside a closed `<details>`) can leave its undragged columns pinned at 48px until the next preview update (#728).
- In a hand-written HTML table whose body rows have more cells than its header row, the extra columns collapse to zero width once a column is dragged; Markdown tables are unaffected (#729).

## [3000.0.8] - 2026-11-01

This release adds folder workspaces, unified document zoom, and draggable table-column resizing, restores automatic update checks, and fixes a batch of preview-rendering, toolbar, export, and scroll-sync bugs.

### Added

- Add draggable table column resizing in the live preview: drag a column-boundary handle to resize live, double-click to reset; widths are held in memory only and reset on full preview reload or document close, with no document mutation (#451, #569) -- thanks @aseelye for the contribution!
- Add folder workspaces: browse a folder of Markdown files in a hideable sidebar and open them as native macOS window tabs, via File > Open Folder… or `macdown .` (#493) -- thanks @fluxa (JM Fluxà) for the contribution!
- Add unified document zoom: ⌘+ / ⌘− / ⌘0 and a toolbar preset dropdown drive one shared zoom level across every open document window, persisting across launches (#529, #518, #470, #335, #552) -- thanks @leevi2010-cursor for the contribution!
- Restore automatic update checks and the Check for Updates… menu item, on Sparkle 2 with EdDSA-signed updates (#129, #556, #557)

### Changed

- Reduce "keep/discard" dialogs on external file changes: coalesce rapid write notifications, guard against re-entrant prompts, and reload silently when there are no unsaved edits, preserving caret and scroll position across reloads (#543, #550) -- thanks @Maarten-TL for the report!
- Add paragraph and list-item scroll-sync reference points alongside headers/images, and follow the cursor on click and arrow-key moves (not just viewport scroll, and not while typing) when Sync Panes is on, reducing drift in header-sparse sections (#562, #563, #600) -- thanks @macnotes for the contribution!

### Fixed

- Fix heading anchor links copied from GitHub-rendered Markdown not resolving for common headings: heading IDs now strip common punctuation such as em dashes and curly quotes, lowercase Latin-1 letters, and preserve hyphen runs as GitHub does, in the preview, HTML export, and Quick Look (#503, #512) -- thanks @falcon-enoc for the report and the contribution!
- Port four low-risk fixes from upstream MacDownApp/macdown#1379: fix a potential crash reaching the editor through a dangling outlet, correct Homebrew detection in the Terminal preferences pane (it never worked — `NSTask` cannot resolve a bare `brew` path), replace deprecated `-insertText:`, and remove stale xib outlet warnings (#526, #528) -- thanks @wltb (Roberto Bissanti) for the contribution!
- Fix internal anchor links being lost in exported PDF by injecting PDF link annotations after export, so TOC and heading links are clickable (#504, #516) -- thanks @falcon-enoc for the report!
- Fix Mermaid/Graphviz diagrams not rendering in the live preview when Syntax Highlighting is off (#533, #540) -- thanks @AgardnerAU for the report and the contribution!
- Fix Mermaid/Graphviz diagrams not rendering in HTML export when "include highlighting" is off, the export-path counterpart of the preview fix above (#541, #542)
- Add `img { max-width: 100% }` to the four bundled themes that lacked it (Clearness, Clearness Dark, Solarized Dark, Solarized Light), preventing wide images from overflowing the preview pane (#546, #547) -- thanks @versuchshaus (Stephan von Lingelsheim) for the contribution!
- Fix bundled preview stylesheet fixes never reaching users who had already launched the app once; the user Styles directory is now an override layer with bundle fallback instead of a one-time copy (#548, #555)
- Fix grouped toolbar buttons (Shift Left/Right, Bold, Italic, Underline, Heading 1-3, lists) visibly depressing but doing nothing — a regression in the click-dispatch selector lookup (#566, #567) -- thanks @massimo-cassandro for the report! thanks @stephane-bg for confirming!
- Omit an empty `<thead>` from pipe tables whose header row has no content (#558, #559) -- thanks @macnotes for the contribution!
- Stop copy/cut from advertising a file-representable pasteboard type, which caused Messages.app to paste an attached `.md` file instead of inline text (#571, #572) -- thanks @Paraphraser for the report!

### Known Issues

- In Settings → Rendering, the "Syntax highlighted code block" checkbox can overlap the CSS row (#579). Fixed for 3000.0.9.

## [3000.0.7] - 2026-07-13

### Added

- Show a live word/character/character-no-spaces count for the current editor selection in the count widget, reverting to document totals when nothing is selected (#452)

### Security

- Restrict auto-created link targets to the current document's folder to prevent unauthorized file creation (#386)

### Fixed

- Fix a potential crash (EXC_BAD_ACCESS) reaching the editor through a dangling `MPDocument.editor` outlet, by making it a weak reference instead of `unsafe_unretained` (#1379) -- thanks @wltb (Roberto Bissanti) for the contribution!
- Fix Homebrew detection in the Terminal preferences pane, which never actually worked: the subprocess launched a bare `brew` path that NSTask cannot resolve (it does not search `PATH`), so the check failed silently every time; MacDown now resolves Homebrew's absolute location before launching and modernizes the subprocess around `NSTask.terminationHandler` to avoid a preferences-pane hang risk (#526, #1379) -- thanks @wltb (Roberto Bissanti) for the contribution!
- Replace deprecated `-insertText:` with `-insertText:replacementRange:` at the editor autocomplete and new-paragraph insertion sites (#1379) -- thanks @wltb (Roberto Bissanti) for the contribution!
- Remove stale `location`/`supportText` outlet connections in the Terminal preferences nib that logged a "Failed to connect outlet" warning on every load (#1379) -- thanks @wltb (Roberto Bissanti) for the contribution!
- Fix spurious "changed by another application" save conflicts and save failures on remote/FUSE-mounted volumes (e.g. SSHFS) by bypassing NSDocument's atomic temp-file-swap save for non-local destinations and writing directly instead; this should also stop the "does not support permanent version storage" prompt from appearing for those documents, since it's raised from the same code path (#371) -- thanks @gurple for the report!
- Fix the Insert Table toolbar button doing nothing when the editor pane had focus, and corrupting the document when clicked repeatedly (a second table was inserted inside the first table's cell); every click now inserts a clean, well-separated table regardless of which pane has focus (#278) -- thanks @rcuisnier for the report!
- Fix auto-reload silently breaking after an external editor's atomic save by making the local-volume watcher check fall back to the parent directory when the file is transiently missing; also guard resource-file watchers against remote volumes and tear down any prior watcher before re-arming (#478)
- Fix the Preview pane still auto-scrolling toward the editor when typing after Sync Panes was turned off mid-session; toggling Sync Panes now takes effect immediately (settling the panes on disable, re-syncing on enable) without needing to reopen the document (#441) -- thanks @gregwillits!
- Fix blank preview when opening saved or externally-originated documents: the real document file is no longer used as the preview's base resource, which WebKit on macOS 26 can silently refuse to load (e.g. files with the execute bit set by sync clients like OneDrive, or stale TCC/provenance state) (#431, #405) -- thanks @maskedspitz, @songjianbupt, and @craigrodger for the diagnosis!
- Improve render-path responsiveness: single-pass word/character counting, cached body-extraction regex, and bounded renderer polling with cancellation (#388)
- Restrict auto-created link targets to the current document's folder scope (#388)
- Fix line enumeration in scroll sync header scanning to handle `\r\n` and bare `\r` line endings (#388)

## [3000.0.6] - 2026-04-18

This release rebuilds scroll sync around an ownership model that eliminates timing-based race conditions, and fixes several user-reported bugs with preview rendering, Quick Look, and diagram support. The deep dive into the long history of the editor / preview panel scroll synchronization took about a day of persistent work. Hopefully it was worth it!

### Fixed

- Fix view menu "Hide/Restore" pane labels not updating (#377, #310) -- thanks @gregwillits for the report!
- Fix scroll sync jump during typing and remaining sync gaps (#342)
- Fix preview rendering stuck blank on new documents (#358) -- thanks @rcuisnier for the report!
- Fix multiple Mermaid/Graphviz diagrams not rendering (#331, #332) -- thanks @rcuisnier and @gino-santerre-telus for the reports!
- Fix stale image preview after external atomic save (#349) -- thanks @bh18-nuff for the report!
- Fix Quick Look extension: blank preview, missing entitlements (#367)
- Fix word count throttle for smoother updates (#294) -- thanks @benel for the report!
- Fix preference panels to be resizable with centered content (#361, #362) -- thanks @rcuisnier for the reports!

### Added

- Live-edit Graphviz re-rendering via MutationObserver (#332)

## [3000.0.5] - 2026-04-07

Highlights include Quick Look support for Markdown files, new preview themes for GitHub Dark, Google Docs, and Gmail, improved file watching, and resolutions for many user-reported issues.

### Security

- Fix CVE-2019-12138 (directory traversal) and CVE-2019-12173 (RCE via app bundle links) in the preview pane's file:// navigation handler (#356, #351) — reported by @jhengels

### Fixed

- Fix file watcher dropping after atomic save by external editors (#354) — reported by @btsai, contributed by @BenCello
- Fix editor scroll jump during typing at end of long documents (#343)
- Fix Mermaid diagrams not rendering during live preview (#333) — reported by @rcuisnier
- Fix preview scroll jump when MathJax is enabled (#330) — reported by @causalcat
- Fix PDF/print margins to respect Page Setup and remove double margins (#329)
- Fix style reload not updating Preview pane (#328) — reported by @gregwillits
- Fix main thread crash in userDefaultsDidChange (#323)
- Fix split view not maintaining 1:1 ratio on resize or maximize (#321) — reported by @5T33Z0
- Fix Help Menu document window sizing behavior (#319) — reported by @gregwillits
- Fix dollar-sign math highlighting being applied unconditionally (#317)
- Fix editor pane menu item not toggling to Restore (#316) — reported by @gregwillits
- Fix "Move To" failing on macOS Sequoia with ViewBridge error 14 (#303) — reported by @whispersnowleopard
- Fix word count not updating during typing (#296) — reported by @benel
- Disable intra-word emphasis by default to prevent underscore false positives (#295) — reported by @pringshia

### Added

- GitHub2 (Dark) preview theme (#350) — contributed by @withakay
- Google Docs and Gmail preview themes (#348) — contributed by @petems
- Watch local CSS/JS resources and refresh Preview automatically on change (#327)
- Auto-save preference to control automatic document saving (#326)
- Support for user-provided Prism syntax highlighting themes (#324) — reported by @gregwillits
- Allow flexible space, space, and separator items in toolbar customization (#322) — reported by @gregwillits
- Quick Look preview extension for Markdown files (#299) — reported by @caius
- Complete i18n/localization coverage for shell utility strings (#298)
- Hide YAML front matter in Preview instead of rendering as an HTML table (#312) — reported by @whispersnowleopard
- Automatic file reload when a document is modified by an external editor (#297) — reported by @btsai

### Changed

- FileURLInlining code cleanup using more idiomatic Objective-C (#304) — contributed by @wltb

## [3000.0.4] - 2026-01-25

This release focuses on editor stability and usability fixes, addressing scroll jumping issues, window positioning, text substitution bugs, and Markdown rendering edge cases.

### Fixed

- Fix smart quote substitution causing unwanted characters (#289, #285) -- thanks @5T33Z0 for the report!
- Fix editor jumping when typing at end of long documents (#288, #282) -- thanks @rcuisnier for the report!
- Fix preview scroll jumping during editing (#282) -- thanks @rcuisnier for the report!
- Fix new document windows opening at bottom-left (#286) -- thanks @mbinkhorst for the contribution!
- Fix Graphviz and Mermaid button positioning in Compilation Settings (#280, #277) -- thanks @rcuisnier for the report!
- Fix adjacent shortcut-style links not rendering correctly (#275, #25)
- Fix text substitution settings not persisting (#263) -- thanks @5T33Z0 for the report!

## [3000.0.3] - 2026-01-15

This release graduates from beta with bug fixes for export, code block rendering, and text substitutions, adds a new dark preview theme, and introduces interactive checkbox support.

### Added

- Add GitHub Tomorrow dark preview theme (#273, #106) -- based on @elsiehupp's contribution to MacDown
- Enable interactive checkbox support by default (#270, #269) -- thanks @rosmur for the feature request!

### Fixed

- Fix export/print when Preview Pane is hidden (#274, #16)
- Fix fenced code block rendering without preceding blank line (#272, #36)
- Fix square brackets vanishing in code blocks (#272, #37)
- Disable text substitutions by default for all users (#268, #263) -- thanks @5T33Z0 for the report!

### Changed

- Refactor file inlining for drag-and-drop (#248) -- thanks @wltb for the contribution!

### Documentation

- Add documentation for the table of contents token feature (#265) -- thanks @sbeitzel for the contribution!

## [3000.0.3-beta.1] - 2026-01-09

This beta release upgrades Mermaid to v11.12.1, adds bidirectional scroll sync, and includes several bug fixes for Markdown rendering, drag-and-drop, and settings persistence.

### Added

- Upgrade Mermaid to v11.12.1 for improved flowchart rendering (#262, #35)
- Add bidirectional scroll sync between preview and editor (#261, #258) -- thanks @dadvir!
- Code-sign the macdown CLI binary (#239, #238) -- thanks @henryhchchc!

### Fixed

- Fix lists not rendering immediately after paragraphs (#260, #254) -- thanks @justinabrahms!
- Fix tab characters causing unexpected line breaks near line end (#256)
- Fix persistence of Substitutions and Spelling settings (#252)
- Fix drag-and-drop for images and mixed file types (#240, #244, #247) -- thanks @wltb!

### Documentation

- Update README for 2026 (#246) -- thanks @brianzelip!

## [3000.0.2] - 2025-12-30

This release removes remote image loading from the built-in help file, fixes broken localization for German and Slovak, and expands unit test coverage.

MacDown 3000 is now available via Homebrew. Try it!

```bash
brew install --cask macdown-3000
```

### Fixed

- Import help.md images locally to eliminate external d.pr network requests (#232) -- thanks @robbyt!
- Fix broken German (DE) and Slovak (SK) localizations (#230) -- thanks @emsspree!

### Infrastructure

- Expand unit test coverage with notification, lifecycle, and edge case tests (#233, #235)
- Add workflow to submit PRs to homebrew-cask on release (#225, #226)

## [3000.0.1] - 2025-12-20

This patch release fixes three bugs affecting the editor and preview pane.

### Fixed

- Fix CSS style and syntax highlighting theme changes not applying in Preview pane (#219, #221) -- thanks @kojika!
- Fix copy-paste regression in editor (#214, #220) -- thanks @sveinbjornt!
- Add smart paste linkification for selected text (#222, #223)

## [3000.0.0] - 2025-12-13

This release finalizes the MacDown 3000 platform with expanded internationalization support and improved clipboard handling for Markdown content.

### Added

- Add complete localizations for Russian, Arabic, Hindi, Ukrainian, and Hebrew preferences (#212)

### Fixed

- Add markdown UTType when copying from editor to improve clipboard compatibility (#208)

## [3000.0.0-beta.3] - 2025-12-07

This release addresses several bug fixes including a critical issue where both editor and preview panes could be hidden simultaneously, improvements to the preview pane reload behavior, and removes the deprecated plugin system.

### Fixed

- Fix hiding both editor and preview panes bug (#207, #23)
- Fix preview pane Reload to re-render instead of loading raw markdown (#204)
- Fix download button to directly download DMG file (#202)
- Fix documentation typos and add missing Oxford commas (#206)
- Fix version number in About pane and Credits.rtf formatting

### Removed

- Remove deprecated plugin system (#205)

## [3000.0.0-beta.2] - 2025-11-26

### Fixed

- Fix line breaking in HTML exports (#191)
- Fix horizontal rule regex edge cases and fragile header detection (#185)
- Fix Markdown preferences display for Korean locale (#176)
- Fix buffer overflow in toolbar initialization - Intel Mac crash (#178)
- Fix hang-on-launch issue on macOS Sequoia (#170)

## [3000.0.0-beta.1] - 2025-11-24

### Fixed

- **Hang on launch for macOS Sequoia** - Fixed initialization deadlock affecting macOS 15.x (#169, #170)
- **Intel Mac toolbar crash** - Fixed buffer overflow in toolbar initialization (#178)
- **French localization errors** - Corrected translation issues in French language files (#172)

### Infrastructure

- **Intel CI testing** - Added dedicated Intel Mac testing with diagnostic logging (#177)
- **Unsigned artifact preservation** - Retained unsigned builds in dry run workflow (#171)

## [3000.0.0-beta.0] - 2025-11-21

### Major Changes

- **Rebranded as MacDown 3000** - New identity and versioning scheme for the modernized Markdown editor
- **Apple Silicon support** - Native arm64 builds with full compatibility alongside Intel x86_64 builds
- **Modernized project infrastructure** - Updated to Xcode standards with improved CI/CD automation

### Fixed

- **Preview pane flickering** - Fixed by reverting WebCache disabling approach (#9, #109)
- **Editor/preview pane sync issues** - Fixed loss of sync caused by image loading delays (#39, #145)
- **Mermaid gantt diagram rendering** - Corrected diagram rendering output (#18, #151)
- **Open Recent menu on macOS Sonoma** - Restored functionality on recent macOS versions (#32, #119)
- **Shell utility installation on macOS Sonoma** - Fixed installation process compatibility (#38, #120)
- **Code block overflow in PDF exports** - Improved handling and documented remaining issues (#125, #130)
- **Compiler warnings** - Resolved all compiler warnings for cleaner builds

### Changed

- **Updated application namespace** - Changed from original MacDown NSID to new namespace (#128)
- **Upgraded dependencies** - Updated CocoaPods, Hoedown, Prism, and other core dependencies (#132)
- **Strikethrough syntax** - Enabled by default for better Markdown compatibility (#45, #102)

### Removed

- **Travis CI** - Replaced with GitHub Actions
- **Broken Transifex references** - Cleaned up obsolete translation service integrations (#127)
- **Sparkle auto-updates** - Temporarily disabled pending modernization

### Known Issues

- **Hoedown parser limitations** - Documented edge cases in Markdown parsing that users should be aware of

### Infrastructure

- **GitHub Actions CI/CD** - Complete migration from Travis CI with matrix testing for multiple macOS versions
- **Regression tests** - Tests for known Hoedown parser limitations and issue #39 edge cases (#148, #149)
- **File I/O and document lifecycle tests** - Enhanced testing coverage for document operations (#90, #97)
- **Unit test coverage** - Expanded test suite with rendering, document I/O, scroll sync, and syntax highlighting tests
- **Code coverage reporting** - Integrated code coverage metrics in CI/CD pipeline (#114)
- **Release automation** - Fully automated release process with git-tag-only versioning (#155)
- **Code signing automation** - Added automated code signing and release builds (#69)
- **Developer setup script** - Streamlined local development environment setup (#71)
- **Updated npm dependencies** (#71)

---

## Previous Releases

For historical changelog information about MacDown versions 0.6.x through 0.8.0d71, please refer to the original [MacDown repository](https://github.com/MacDownApp/macdown).
