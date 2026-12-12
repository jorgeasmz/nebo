# nebo

Command-line tool for PDFs exported from **Nebo (MyScript)** and for Nebo's own
**`.nebo`** notebooks. It:

- reduces PDF size without rasterizing (stroke simplification, coordinate
  rounding, recompression; image resampling only with `--images` or `--fit`);
- optionally gives the page a black background (`--dark`);
- converts `.nebo` notebooks to a vector PDF, including Nebo's invisible layer of
  recognized handwriting (searchable, selectable, copyable).

Single Python 3 script. The format of `.nebo` files is documented in
[`nebo-format.md`](nebo-format.md).

## Examples

```bash
nebo notes.pdf               # strokes only, images untouched (whatever the resulting size)
nebo notes.pdf --images      # strokes and images (whatever the resulting size)
nebo notes.pdf --fit         # until ≤ 10 MB: strokes first, then images
nebo notes.pdf --fit 8MB     # same, until ≤ 8 MB
```

## Requirements

- Python ≥ 3.8
- `pikepdf` (pulls in Pillow) — required
- `pypdfium2`, `numpy` — only for `--verify`

## Installation

```bash
bash install.sh
```

Creates a virtual environment in `~/.local/share/nebo-cli/venv`, installs the
dependencies with `pip` and writes the command to `~/.local/bin/nebo` (which must
be in `PATH`). Re-run to update. It also removes a previous install under the old
name `nebo-shrink`.

Without the installer: `pip install pikepdf pypdfium2 numpy`, then `python3 nebo …`.

Uninstall: `rm -rf ~/.local/share/nebo-cli ~/.local/bin/nebo`

## Synopsis

```
nebo [options] FILE [FILE ...]
```

`FILE` is a PDF or a `.nebo` notebook (detected by extension or by content).

| Input     | Mode                               | Output                       |
| --------- | ---------------------------------- | ---------------------------- |
| PDF       | default / `--images` / `--fit` | `NAME_compressed.pdf`      |
| PDF       | `--dark`                         | `NAME_compressed_dark.pdf` |
| PDF       | `--dark-only`                    | `NAME_dark.pdf`            |
| `.nebo` | default                            | `NAME.pdf`                 |
| `.nebo` | `--dark`, `--dark-only`        | `NAME_dark.pdf`            |

Originals are never modified. PDFs whose name already ends in `_compressed` or
`_dark` are skipped. For `.nebo`, an existing `NAME.pdf` not produced by this
tool is not overwritten (use `-o`). PDFs whose Creator/Producer don't mention
Nebo or MyScript are refused unless `--force`.

## Options

| Option                 | Meaning                                                                                                                                                                |
| ---------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `-o, --output FILE`  | Output file (single input only)                                                                                                                                        |
| `-d, --outdir DIR`   | Output folder                                                                                                                                                          |
| `-i, --images`       | Also compress images (by default only strokes are compressed)                                                                                                          |
| `-f, --fit [SIZE]`   | Compress in steps until the file is ≤ SIZE (default `10MB`): strokes first, then images (images included even without `--images`). Alias: `-m, --max-size SIZE` |
| `-t, --tolerance PT` | Douglas-Peucker tolerance in PDF points (default `0.15` ≈ 0.05 mm)                                                                                                  |
| `--decimals N`       | Decimal places kept in PDF stroke coordinates (default `1`)                                                                                                          |
| `--image-dpi PPI`    | With `--images` or `--fit`: resample images drawn above 1.3 × PPI down to PPI (default `300`)                                                                   |
| `--keep-images`      | With `--fit`: never touch images, reach the size with strokes only (not combinable with `--images`)                                                                |
| `--no-text`          | `.nebo` only: omit the recognized-text layer                                                                                                                         |
| `--dark`             | Black background, neutral colours inverted                                                                                                                             |
| `--dark-only`        | `--dark` without any compression (not combinable with `--fit`)                                                                                                     |
| `--verify`           | Render original and result, warn if a page differs by > 0.5 % of pixels (PDF input only)                                                                               |
| `--skip-done`        | Skip inputs whose output exists and is newer                                                                                                                           |
| `--force`            | Process PDFs that don't look like Nebo/MyScript exports                                                                                                                |
| `-q, --quiet`        | Only warnings and errors                                                                                                                                               |

**Exit codes:** `0` ok · `1` error · `2` invalid arguments · `3` `--fit` target not reached · `4` `--verify` found differences.

## PDF compression

1. **Strokes** (always). Nebo writes each stroke as a filled outline (`m`/`l`
   runs). Every run of `l` operators is simplified with Douglas-Peucker at the
   given tolerance; shapes smaller than 6 × tolerance (dots, accents) are left
   intact. Coordinates are rounded to `--decimals`.
2. **Images** (only with `--images`, or in the image steps of `--fit`). Image
   XObjects drawn above 1.3 × `--image-dpi` (effective ppi from the CTM at the
   `Do`) are resampled with Lanczos. RGB images are quantized to a 256-colour
   palette (PNG predictor, Flate) when the mean error is ≤ 1.5 levels, otherwise
   encoded as JPEG q90. Images with masks/SMask/Decode, or used only inside form
   XObjects, are skipped. An image is replaced only if the new stream is smaller.
3. **Recompression** (always, lossless). Streams recompressed, object streams
   generated, unreferenced resources removed; written atomically (temp file +
   rename).

Without `--fit` the result is written whatever its size. Text, fonts and colours
are not changed; an existing text layer is preserved.

**`--fit` steps** (each re-runs the whole process from the original; stops at the
first that fits):

| Level | What    | Steps                                                                 | Visible?   |
| ----- | ------- | --------------------------------------------------------------------- | ---------- |
| 1     | strokes | 0.15 → 0.2 → 0.25 → 0.3 pt (images untouched, unless `--images`) | no         |
| 2     | images  | 300 → 250 → 200 → 150 ppi (strokes at 0.3 pt)                      | no         |
| 3     | strokes | 0.4 → 0.5 pt (images at 150 ppi)                                     | yes, warns |
| 4     | images  | 120 → 100 ppi (strokes at 0.5 pt)                                    | yes, warns |

With `--keep-images`, levels 2 and 4 are skipped. If no step fits, the result of
the last step is kept and the exit code is 3.

## `--dark`

1. A black rectangle covering the MediaBox is painted first; default fill and
   stroke colours are set to white.
2. Every colour set with `g/G`, `rg/RG`, `k/K` or `sc/scn/SC/SCN` in a gray, RGB,
   CMYK, Cal* or ICCBased space is inverted (brightness `v → 1 − v`) when its RGB
   channels differ by ≤ 0.04. Applied recursively to form XObjects.
3. Other colours, images, patterns, shadings, Indexed/Separation/Lab spaces and
   annotations are untouched.

## `.nebo` conversion

A `.nebo` is a ZIP (`rel.json` page order, `pages/<id>/ink.bink`,
`pages/<id>/page.bdom`, `objects/` images). Per page (A4, coordinates in mm):

- **Ink** (`ink.bink`): compressed strokes (i16 deltas, 1/508 mm), raw strokes,
  ruler lines and elliptic arcs; deleted records keep their index. The transform
  table (affine matrices per index range) is applied in order. `.STYLE` records
  give colour, alpha and pen width. Strokes are written as stroked polylines
  (round caps/joins), simplified with Douglas-Peucker; FountainPen width is drawn
  as 0.72 × the nominal width (measured against a Nebo export).
- **Highlighter** (translucent colour without its own width, or brush
  `Highlighter`): drawn as Nebo's chisel tip — the area swept by a 5 mm segment
  (`style.css` `.component-brush`) tilted 20° from vertical, top to the right.
  Each step of the path is a parallelogram; all are wound the same way and filled
  once (nonzero), so overlaps don't darken. The highlighter layer is drawn above
  images and below the ink.
- **Images** (`page.bdom`): file name, rectangle and transform matrix; JPEGs are
  embedded as is, PNG alpha becomes an SMask. They are resampled only with
  `--images` or in the image steps of `--fit`, as for PDFs.

### Recognized-text layer

Source: `page.bdom`, a binary XML tree, element `textField > textResult`:
`text > word(ref, selected)` → `wordSegment > wordCandidate[selected] > char(ref, selected)` → `charSegment(range, line) > charCandidate[selected]`; `lines > line(y = baseline in mm)`. Ranges address strokes and points (`[12:0,14:37$]`).

Layout, matching Nebo's own PDF export:

- one glyph per recognized character, text render mode 3 (never painted);
- horizontal extent from the ink of the character's strokes/points (after
  transforms): within a word, boundaries at the midpoint between neighbouring
  inks, 0.25 mm added at both ends; a space glyph after each word;
- baseline = recognized line (shifted with the ink if the block was moved after
  recognition); font size per block = last `.STYLE font-size` covering its first
  stroke, else `DWLineGap / line-height`;
- blocks ordered by their lowest stroke index; each in `/Span <</Lang (xx-YY)>>`
  marked content.

Encoding: one Type0 / Identity-H font shared by all pages, with an embedded
272-byte TrueType whose single glyph is a box (descent to ascent) and a
`ToUnicode` CMap assigning one CID per distinct character string (any Unicode,
including combining sequences). Per character `Tz` (width) + `Tj`; one `Td` per
word, since each `Tj` advances exactly to the next character. Characters outside
the BMP (emoji produced by the recognizer) are dropped, as Nebo does.

If a page's recognition data can't be parsed, that page gets no text layer and a
warning is printed; the drawing is unaffected.

## Verification

Measured against PDFs exported by Nebo (6.3, Android) for the same pages:

- strokes within 0.25 mm of Nebo's, same count and colours; ruler lines within
  0.01 mm; image placement exact; 0.4–0.7 % of pixels differ (constant stroke
  width vs Nebo's variable one);
- text layer: same text except emoji, combining marks and some spaces; character
  edges within 0.53–0.64 pt on average (pypdfium2); same word boxes in poppler and
  pdfplumber; whole words in pdf.js (Nebo's fragments there); 0 pixels changed by
  the layer; +7 % file size.

## Limitations and assumptions

- `.nebo` reading is reverse-engineered from a single notebook (Nebo 6.3.0,
  Android, iink SDK 4.0.0). Other versions may differ; on failure the tool reports
  an error instead of writing a wrong PDF.
- Not verified against a Nebo export: strokes without a style record use the
  default pen (black, 0.625 mm). The highlighter's 20° tilt was measured on a
  screenshot of Nebo (band height 4.7 mm = 5 mm × cos 20°), not on an exported PDF;
  its colours are taken from the file (on screen, in dark mode, Nebo shows some
  of them darker).
- Text layer: when a recognized baseline is more than 6 mm from the centre of its
  ink (≈ 2 % of lines in the test notebook), it is placed 1.6 mm below the ink
  centre instead. Not verified against Nebo.
- Text converted to typeset text and typeset maths in `.nebo` are not drawn.
- `--dark` was tested on synthetic Nebo-like PDFs only; it assumes ink is
  exported in light-mode colours. Images keep their own background;
  semi-transparent ink is blended over black.
- `--force` assumes coordinates in PDF points; use `--verify`.
- Tolerances above 0.3 pt visibly thin strokes (only used as `--fit` last resort).
- Single-threaded pure Python.

## Credits

Written by Claude (Anthropic's AI model) at the request of and in collaboration
with the repository owner, including the reverse engineering of the `.nebo`
format.
