# ExpenCircle feature guides

The 20 static articles live under `web/discover/guides/`. The landing page links
to the searchable library. All article content is rendered into HTML, including
the quick answer, instructions, example, limitations, FAQs and narration.

- Editorial source: `scripts/feature_guide_content.py`.
- Layout/publishing: `scripts/build_feature_guides.py`.
- Shared presentation: `web/discover/guides/guides.css` and `guides.js`.
- Capture/narration/render sources: `output/feature-videos/source/`.
- Published media: `web/discover/media/`, shared across articles.
- Screenshots: actual app captures resized as WebP. Control-shaped annotations are
  accessible HTML controls positioned over the unchanged screenshots. The reviewed bounds and shapes live in `scripts/guide_annotations.py`.

Regenerate the articles after changing editorial content:

```powershell
python scripts/build_feature_guides.py
```

Preview and verify in separate terminals:

```powershell
python scripts/serve_discover.py
```

```powershell
$env:EC_GUIDE_URL='http://127.0.0.1:8783'
python scripts/check_feature_guides.py
```

The preview supports HTTP byte ranges, which are needed for reliable video
chapter seeking. The checker validates all guides at 390px and 1440px, local
assets, JSON-LD, unique metadata, filters, control bounds, annotations and representative 4K
playback. Review screenshots are saved under `output/guide-review/`.

Each article references a chapter of one shared, narrated 4K film. Video assets
use `preload="none"`; image assets load lazily. Captions and transcripts are
provided. No third-party video embed is required.

SEO includes canonical URLs, Open Graph metadata, Article/BreadcrumbList/
VideoObject structured data, `web/discover/sitemap.xml`, and `web/robots.txt`.
The sitemap lists public guides only. Publication dates describe the guide
release; update them deliberately when republishing substantive revisions.

Screens use sample data. Android SMS is a suggested-entry demonstration, Cloud
shows configuration rather than a completed upload, checkout uses isolated
sample prices, and Family live multi-account testing remains pending. These
limits are visible in the corresponding articles. Do not remove the labels
until the behaviours have actually been verified in the live app.
