# ExpenCircle feature guides

The library includes 36 generated walkthroughs and 26 hand-authored articles under `web/discover/guides/`. The builder preserves the hand-authored pages, library index and sitemap. Keep the card copy, CollectionPage list and sitemap aligned manually when changing guide titles or URLs. The landing page links
to the searchable library. Walkthrough content is rendered into HTML, including
the quick answer, instructions, example, limitations, FAQs and narration.

- Walkthrough sources include `scripts/feature_guide_content.py`, `scripts/everyday_guides.py` and `scripts/guide_media/practical_notes.json` for the page titles and practical sections.
- Layout/publishing: `scripts/build_feature_guides.py`.
- Shared presentation: `web/discover/guides/guides.css` and `guides.js`.
- Topic storyboards: `scripts/guide_media/demos.txt`. Each slug has ordered rows of capture key, title, narration and zoom start (in 412 × 842 coordinates).
- Each article has a standalone MP4, poster and English captions in `web/discover/media/demos/`. The player and VideoObject share the same file.
- Screenshots: actual app captures resized as WebP. Control-shaped annotations are
  accessible HTML controls positioned over the unchanged screenshots. The reviewed bounds and shapes live in `scripts/guide_annotations.py`.

For new footage, place isolated sample captures under `output/refresh` and matching MP3s in `output/refresh/guide-voice` named with the MD5 of the UTF-8 narration. These local working files are not shipped. Set FFMPEG to the ffmpeg executable and run `python scripts/render_guide_demos.py <slug>` with Chrome and Playwright installed. Review the full and enlarged controls before publication. The renderer updates the duration and transcript in demos.json.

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
seeking. The checker validates all guides at 390px and 1440px, local
assets, JSON-LD, unique metadata, filters, control bounds, annotations active sidebar links in both scroll directions and 4K
playback. Review screenshots are saved under `output/guide-review/`.

Each generated article has a separate narrated 4K video. Video assets
use `preload="none"`; image assets load lazily. Captions and transcripts are
provided. No third-party video embed is required.

SEO includes canonical URLs, Open Graph metadata, Article/BreadcrumbList/
VideoObject structured data, `web/discover/sitemap.xml`, and `web/robots.txt`.
Run `python scripts/check_search_pages.py` to validate the full public sitemap and link graph. Publication dates describe the guide
release; update them deliberately when republishing substantive revisions.

Screens use sample data. Android SMS is a suggested-entry demonstration, Cloud
shows configuration rather than a completed upload, checkout uses isolated
sample prices, and Family live multi-account testing remains pending. These
limits are visible in the corresponding articles. Do not remove the labels
until the behaviours have actually been verified in the live app.
