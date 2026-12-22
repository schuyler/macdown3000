# Community themes

MacDown bundles nine coordinated palettes from
[mfeilen/macdown3000-themes](https://github.com/mfeilen/macdown3000-themes),
pinned to commit `20a444e37182cf75e3f021ac5811ce7ceec59049`. The rest of the
collection is available at
[mfeilen/macdown3000-themes](https://github.com/mfeilen/macdown3000-themes).
The upstream Prism CSS snapshot is `PrismJS/prism-themes` commit `447479f`.

Choose a palette in **Settings → Editor → Theme**, its matching preview CSS in
**Settings → Rendering**, and the corresponding code highlighting theme.
The `+` editor variant also changes heading sizes. The three settings remain
independent; importing these themes does not change existing preferences.
The table below maps the readable palette name to its highlighting filename;
MacDown derives the highlighting menu title by removing `prism-` and `.css`
and capitalizing the filename.

The files use the existing bundle resource lookup. User files with the same
names continue to override bundled resources. Nothing is installed into
Application Support; an unmodified stock copy found there is removed at
launch. The upstream installer and converter are
not shipped or executed. Both application and Quick Look build resources
consume the same tracked Prism overlay.

## Local change and review

The theme assets are byte-identical to the pinned source. Original author
comments and license notices are preserved. `COMMUNITY-THEMES-LICENSE.txt`
accompanies the assets in the bundle; it carries the MIT licenses of the
editor/preview conversion and of the Prism collection. See
[individual author credits](community-credits.md).

The manifest records every theme asset's SHA-256 and all nine palette mappings. The contract test verifies asset integrity,
absence of remote CSS resources and active CSS expressions, and parses all
18 editor variants through the actual PEG style parser. It also accepts a
built application's Resources directory to verify packaging.

These are optional artistic palettes. They have different contrast levels;
this integration does not certify every token as WCAG accessible. Select a
palette appropriate to your needs. No automated color correction changes the
original palette. Print rendering continues to use MacDown's print settings.

## Palettes

| Editor / preview palette | Code highlighting filename |
| --- | --- |
| Dracula | `prism-dracula.css` |
| Gruvbox Dark | `prism-gruvbox-dark.css` |
| Gruvbox Light | `prism-gruvbox-light.css` |
| Night Owl | `prism-night-owl.css` |
| Nord | `prism-nord.css` |
| One Dark | `prism-one-dark.css` |
| One Light | `prism-one-light.css` |
| VS Code Dark Plus | `prism-vsc-dark-plus.css` |
| a11y Dark | `prism-a11y-dark.css` |
