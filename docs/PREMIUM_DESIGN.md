# ExpenCircle visual and motion direction

Checkpoint before redesign: `7187c50`. Implementation branch:
`codex/premium-design-motion`.

## Evidence and interpretation

- [Apple design principles](https://developer.apple.com/design/human-interface-guidelines/design-principles): familiarity, user agency, consistency and clear purpose. Application: familiar navigation labels, existing finance flows, recoverable actions and a single visual vocabulary.
- [Apple materials](https://developer.apple.com/design/human-interface-guidelines/materials): reserve glass for navigation and controls; preserve readable content. Application: localised translucent navigation, opaque finance cards and a high-contrast fallback.
- [Apple motion](https://developer.apple.com/design/human-interface-guidelines/motion): brief, purposeful, optional feedback; avoid holding users up. Application: finite transitions, immediate input, no decorative loops or delayed saves.
- [NN/g aesthetic usability research](https://www.nngroup.com/articles/aesthetic-usability-effect/): attractive interfaces can improve perceived usability, but appearance cannot resolve substantial interaction problems. This is not evidence that our redesign increases conversion or retention; those outcomes require measurement.
- [NN/g animation research](https://www.nngroup.com/articles/animation-usability/): motion can explain state changes and direct attention; frequency and purpose matter. Application: show a new entry arriving, the selected destination changing and budget progress updating.
- [NN/g response time guidance](https://www.nngroup.com/articles/response-times-3-important-limits/): fast feedback preserves the feeling of direct manipulation. Application: no artificial waiting, no extra requests for animation, no blocking choreography.

These principles suggest a more predictable, legible and responsive experience.
They do not establish a special psychological formula behind Apple's sales.

## Shared presentation

Bundled Inter typography (SIL OFL included), neutral canvas, white information
surfaces, consistent controls, subtle outlines, emerald brand accent, restrained
font weights and stable number alignment. Existing category/status colours keep
their meaning. No changes to pricing, calculations, permissions or data scope.

## Motion vocabulary

| Use | Duration | Behaviour |
|---|---|---|
| Press feedback | 120 ms | Small, reversible scale; existing control handles input |
| Selected navigation / controls | 240 ms | Colour/shape feedback |
| Tab content | 300 ms | One current child, slight movement and opacity |
| New entry | 240 ms | Stable keyed reveal; existing entries do not replay |
| Budget progress | 300 ms | Visual interpolation; labels/semantics expose actual value |
| Website section | 500 ms | Reveal once as it enters view |
| Website hero | 600–750 ms | One introductory product composition |

MediaQuery disableAnimations/accessibleNavigation and CSS reduced-motion
preferences bypass custom motion. Glass is limited to navigation and falls
back to an opaque surface for high contrast. No new animation dependency,
permanent ticker, autoplay audio or artificial loading interval is introduced.

## Verification

Run existing Flutter coverage and dedicated motion regression tests. Review
actual seeded app screens at mobile and desktop widths, plus website/blog/admin
layouts. Check keyboard focus, repeated entry creation, rapid tab changes,
reduced motion and existing navigation links. Browser screenshots alone cannot
establish native handset frame-rate or battery impact; physical-device profiling
is still required before making those performance claims.

## Adaptive appearance

Settings → Appearance provides System (the initial default), Light and Dark.
The choice is device-local, survives sign-out and reopening, and changes the
theme in place without replacing the navigator or clearing an in-progress form.
The website, guides and console offer the same three choices in the header.
On web, they share the Flutter preference key on the same origin.

[Apple's Dark Mode guidance](https://developer.apple.com/design/human-interface-guidelines/dark-mode)
informs the use of base and elevated dark surfaces, adaptive semantic colours
and clear contrast. Dark mode uses a near-black canvas, charcoal information
surfaces, restrained mint controls and brighter status labels. Artwork and
category hues retain their identity. Navigation glass has an opaque high-contrast
fallback; controls continue to respect reduced motion. This is an Apple-inspired
adaptation of ExpenCircle's existing identity.

`AppPalette` is the ThemeExtension for shared semantic colours. Legacy custom
components use `AppPalette.adapt` to preserve their light appearance while
adopting semantic dark colours; new components should use `AppPalette.of(context)`
directly. Theme changes require no server calls, schema changes or extra packages.
Native ad templates also specify appearance-aware text and background colours.

Automated checks cover persistence, rapid selections, system-brightness changes,
explicit overrides, form/route preservation, dark text contrast and large-text
reachability. `scripts/check_dark_appearance.py` captures the actual Flutter
widgets with isolated sample data in both appearances; it also checks membership
buttons after asynchronous loading. `scripts/check_web_appearance.py` checks
the landing page, guides and console at 390/768/1440 pixels, keyboard selection,
system preference and persistence across reloads. Sample-data browser checks
do not replace native-device visual QA or live billing verification.

## Home layout and design concepts

Home retains the compact layout from before the Overview redesign: time greeting,
monthly spending card, reminder carousel, Budget Safeguards, segmented category
preview and recent transactions. The enlarged Overview/Today card and vertical
category redesign were reverted at the owner's request. Future Home redesigns
must be shown as image concepts first and are not installed in app code.

The real Inter Regular/Medium/SemiBold/Bold faces remain, as do the requested
compact reminder actions, the evening check-in setting and the Analytics cleanup.
System remains the default appearance, with explicit Light and Dark overrides.
Motion respects reduced-motion preferences.
