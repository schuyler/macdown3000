# MathJax TeX fonts in the preview

Preview math is typeset by MathJax 2.7.3's HTML-CSS output jax in MathJax's own
TeX web fonts, served from the app bundle. Two things keep it from rendering in
the wrong faces.

## System STIX fonts

The HTML-CSS output jax prefers locally installed fonts, and its default
`availableFonts` names STIX. macOS ships STIX 1.x as system faces WebKit resolves
by name, so without intervention digits and operators render in
STIXGeneral-Regular, which looks like body text. `MathJax/init.js` sets
`availableFonts: []` and `preferredFont: null`; MathJax tests the preferred font
even when it is absent from `availableFonts`, so both are needed.

## Bitmap fallback

When the TeX web fonts don't arrive before MathJax's web-font timeout, the output
jax falls back to bitmap image fonts that pixelate on zoom. The complete 2.7.3
TeX woff set ships in `MacDown/Resources/MathJax/fonts/HTML-CSS/TeX/woff/`
(`Resources/MathJax` is a folder reference, so files there are bundled with no
project edit).

`-[MPDocument webView:resource:willSendRequest:redirectResponse:fromDataSource:]`
serves them:

- `MathJax.js` is redirected to the bundled copy, keeping its `?config=` query.
- Any other request to the `kMPMathJaxCDN` host whose path sits under the
  directory holding `MathJax.js` (`/ajax/libs/mathjax/2.7.3/`) is mapped to the
  same subpath under `Resources/MathJax/`. If that file exists and the
  standardised path stays inside `Resources/MathJax/`, the request is redirected
  to it with the query (`?V=2.7.3`) dropped. Otherwise the request goes to the
  CDN unchanged.

The config, `jax/output/HTML-CSS/jax.js` and `fontdata.js` are not bundled and
still load from the CDN, so with no network math doesn't render at all. Fonts are
local; MathJax as a whole is not.

The preview CSP derives its MathJax origin from `kMPMathJaxCDN` and lists it in
both `script-src` and `font-src`, so a face missing from the bundle still loads
from the CDN rather than being blocked into the bitmap fallback.

## Version coupling

The bundled `MathJax.js` and woff files are 2.7.3 bytes. Changing the version in
`kMPMathJaxCDN` without replacing them maps the new version's paths onto stale
local files. `MPMathJaxLocalFontsTests` requests fonts at a hard-coded `2.7.3`
CDN path, so a version bump fails it; no test checks that the bundled bytes
match the new version.
