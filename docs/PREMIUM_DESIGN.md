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
