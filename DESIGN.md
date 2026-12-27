# Clip web design guidelines

Before creating or changing any web page, read this guide, the [design tokens](docs/tokens.css), and the [Clip web design skill](.agents/skills/clip-web-design/SKILL.md). Complete the visual review below before delivery. Native macOS windows follow the project's AppKit guidelines.

## Audience and design direction

Clip helps Mac users recover copied content. Developers, designers, and writers also need to understand search, privacy, and MCP integration. Explain what Clip does, show it in use, then offer a download and a link to the source. Keep the demo and repository accessible on phones.

GitHub Pages serves static HTML, CSS, and JavaScript. Use system fonts and native browser controls. The site requires no build step or component library.

The [Apple Human Interface Guidelines on layout](https://developer.apple.com/design/human-interface-guidelines/layout) guide the visual design. Establish a clear hierarchy, keep related controls together, and preserve reading order as the window changes size. Reserve translucent glass for the floating navigation bar. All dimensions below are Clip-specific decisions in CSS pixels unless otherwise stated.

| Supporting reference | Application in Clip |
| --- | --- |
| [Carbon spacing](https://www.carbondesignsystem.com/building-blocks/foundations/spacing/overview) | Separate groups with whitespace. Let the parent set the gap between children. |
| [Fluent 2 layout](https://fluent2.microsoft.design/layout) | Use a 4px spacing unit. Keep related elements close and leave larger gaps between groups. |
| [Ant Design layout](https://ant.design/docs/spec/layout) | Align sections to shared edges and keep column gaps consistent. |
| [Atlassian spacing](https://atlassian.design/foundations/spacing/) | Reuse a limited set of named tokens across pages. |

## Grid and alignment

- Center the page container and cap its width at 1120px. Reserve 5vw on each side, clamped to 16–64px. Align navigation, demo, feature grid, use cases, and footer to the same edges on desktop. Section backgrounds can span the viewport.
- Divide the feature grid into 12 equal tracks with 24px gaps. Cards span 7 and 5 tracks in the first row, then 5 and 7 in the second. Use two equal columns for each use case and vertically center the copy and example.
- In a single column, center the feature grid and use cases at a maximum width of 580px. Limit the FAQ reading column to 760px, MCP copy and prompts to 680px, and the hero description to 38em.
- Center the hero and section headings except for the feature heading, which aligns with the left edge of the grid. Left-align card content, code, questions, answers, and prompts.
- Match top padding and title alignment across each card row. Keep illustrations near the bottom, clear of text. Align icons with label centers. Keep segmented controls equal in height and labels on one line.

## Spacing and breakpoints

Use 4, 8, or 12px within controls, 16px between headings and body copy, 24px between copy and actions, and 32, 40, or 48px between groups. Give major sections 96px of padding above and below, reduced to 64px on narrow screens. Assign spacing to one container to avoid stacked margins. Borders, focus rings, shadows, media proportions, and illustrations have their own geometry.

| Viewport width | Layout |
| --- | --- |
| Above 940px | Single-row navigation, two cards per row, two-column use cases, 9:4 demo. |
| Above 720px through 940px | Keep the brand, language control, and download on the first row. Move section links to a second row. Stack cards and use cases with 20px gaps. |
| Above 480px through 720px | Reduce type and spacing. Crop the demo to 3:2 while keeping the relevant action visible in each mode. |
| Up to 480px | Give the repository link its own footer row. Distribute the remaining links evenly. Keep navigation and actions fully visible at 320px. |

Use literal breakpoint values in media queries. Update this table and the review widths together. Offset anchor targets by the navigation height plus clearance. Preserve the visible section's position when switching languages.

## Tokens and hierarchy

Load `docs/tokens.css` before page styles using a path relative to the HTML file. The CSS defines the exact values. The updater loads `scripts/release-note.html` independently. Preserve its self-contained styles, status colors, and reading density. Verify that it loads on its own after changes.

| Role | Usage |
| --- | --- |
| Typography | Use `--font-ui` for system text and `--font-code` for code. Assign `--type-hero` to the single h1, `--type-section` to h2, and `--type-card` to h3. Use 1.16 heading line height. Set `--type-body` to 18px or 16px on narrow screens with 1.65 line height. Use 13–14px for captions and 17px or 15px for primary action labels. |
| Spacing | Each `--space-N` equals N × 4px. Prefer `--section-space`, `--card-padding`, `--grid-gap`, and `--gutter` for their respective roles. |
| Corners | Use `--radius-small` (12px) for swatches, `--radius-panel` (20px) for examples, `--radius-card` (32px) for large cards, and `--radius-pill` for capsules. Keep inner radii smaller than outer radii. |
| Controls | Use `--control-height` (48px) for primary actions, `--compact-height` for navigation and segmented controls, and `--brand-size` (40px) for the brand icon. Aim for 44px touch targets. |
| Color | Use `--canvas`, `--surface`, `--text`, `--muted`, `--link`, and `--action` for both appearances. Keep the hero black or white with neutral headline tones. Concentrate color in demos and actions. Check glass and state contrast in dark mode. |

Give each viewport one clear priority. Use a filled button for downloads and a text link for source code. Show one task per card. Let body copy wrap naturally. Check deliberate phrase breaks in both languages. Use fictional demo data and omit competitor names from the website.

Keep keyboard focus visible and video controls accessible without hover. Honor reduced motion preferences. Keep essential information available without animation.

## Visual review before delivery

1. Render the page in a browser. Capture matching before and after screenshots at 1440×960, 768×960, 390×844, and 320×844. Cover both supported languages and both appearances at each size. For layout changes, also check widths of 480/481, 720/721, and 940/941px. Check both sides of any new breakpoint.
2. Inspect the first viewport and full page. Zoom in on changed areas. Compare edges, column widths, card tops, spacing, action hierarchy, wrapping, icon alignment, and contrast. Look for horizontal overflow, clipping, overlap, stranded punctuation, crowded controls, and unintended gaps.
3. Exercise and capture affected states. Check language changes after anchor navigation, keyboard focus, video hover and exit, playback, touch controls, both demo modes, all three use cases, expanded FAQ answers, and footer links. Verify that videos start paused with reduced motion enabled. Check asset loading and console errors.
4. Fix defects, repeat the same captures, and recheck adjacent widths. Report screenshot paths, environment, coverage, and any unverified states. Keep review images outside the repository.
