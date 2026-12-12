# The .nebo format

Reverse-engineered description of the `.nebo` notebook format ("MyScript Notes"
export of Nebo), as read by `nebo`. MyScript doesn't publish a specification;
everything here was worked out from real files and checked, where possible,
against PDFs exported by Nebo for the same pages.

Observed with Nebo 6.3 for Android (iink SDK 4.0). Other versions may differ.
Statements marked **assumption** are not verified against a Nebo export.

All integers are little-endian. Coordinates are in millimetres, origin at the
top-left of the page, y pointing down.

## Container

A `.nebo` file is a ZIP archive:

| Entry                  | Content                                                      |
|------------------------|--------------------------------------------------------------|
| `rel.json`             | Page order: the keys of `pages`, in order                    |
| `meta.json`            | `pageTitle`; `pageExtent` `[0, 0, 210, 297]` (A4, mm)        |
| `pages/<id>/ink.bink`  | Ink: strokes, shapes, transforms, styles                     |
| `pages/<id>/page.bdom` | Page structure: images, recognition results                  |
| `pages/<id>/style.css` | Default styles (pens, highlighter, text)                     |
| `pages/<id>/meta.json` | Page metadata                                                |
| `objects/`             | Pasted images (PNG/JPEG), referenced from `page.bdom`        |

## ink.bink

Header `BINK` version 5 (channels X, Y in mm, F pressure, T ms), of variable
length. The start of the records is found by trying offsets and keeping the one
that parses the most records.

### Ink records

| Flag (u32)   | Record                                                                      |
|--------------|-----------------------------------------------------------------------------|
| `0x80000000` | Compressed stroke: `u64 µs, f32 x0, f32 y0, u16 ?, u32 class, u32 n`, then `n × i16 dx`, `n × i16 dy` (cumulative, **508 units per mm** = 20 × 25.4), `n × u8 pressure` |
| `0x00000000` | Raw stroke: `u64 µs, u32 class, u32 n, n × (f32 x, f32 y), n × f32 pressure, n × u32 t`. With µs = 0 it is the **frame of a pasted image** (not drawn) |
| `0x00000001` | Shape: `u64 µs, u32 class, 8 bytes`, then a line (class 3111: `f32 x1 y1 x2 y2` + 4 bytes, 44 bytes in total) or an elliptic arc (class 3110: `f32 cx cy rx ry phi start sweep` + 4 bytes, 56 bytes) |
| `0xffffffff` | A deleted record leaves 4 bytes of `0xff`, which still count as an index    |

The **record index** (`sid`) is the position of a record counting deleted ones
(each run of `0xff` bytes counts as length ÷ 4 records). Styles, transforms and
recognition refer to strokes by `sid`.

### Ranges (16 bytes)

`u16 3, u16 first point, u32 first sid, u16 mark, u16 last point, u32 last sid`

Mark `0xff05` = up to the last point of the last stroke (the "last point" field
then holds the number of points); `0x0001` = the range ends inside the stroke (a
stroke can be split between two recognized characters). For ink and styles only
the sids matter; the points matter for recognized text.

### After the ink records

- **Transform table**: repeated `[u32 n][n ranges][6 × f64 a b c d e f]`, with
  x' = a·x + b·y + c, y' = d·x + e·y + f. Applies to moved or rotated
  selections, straightened lines and image frames. Several may apply to the same
  record; they are applied in order.
- **Named records**: `u32 type?, u32 id, u32 0, u32 length + name, u32 n,
  n ranges, u32 length + payload (CSS or JSON)`. Names seen: `.STYLE`, `INPUT`,
  `TEXT_STROKES`, `NON_TEXT_STROKES`, `TEXT_LINE`, `TEXT_BLOCK`, `TEXT`, `WORD`,
  `CHAR`, `DIAGRAM`, `LAYOUT_STROKES`, `SET_AS_SHAPE`, `SHAPE`, `PRIMITIVE`.
  They form an **incremental journal**: there are more `CHAR` records than
  characters (replaced recognitions), and they don't contain the characters. The
  final recognition result is in `page.bdom`. Used by `nebo`:
  - `.STYLE`: ranges + CSS, applied in file order; records with only `color`
    are later recolourings. Ink properties: `color:#rrggbbaa`,
    `-myscript-pen-brush` (`FountainPen`, …), `-myscript-pen-width` (mm).
    Text properties: `font-size` (mm) and `line-height` (1.7, 1.5 or 1.3).
  - JSON of `DIAGRAM`/`TEXT` records: `DWContentFieldName` = `"1/Text<id>"`
    (the matching `textField` in `page.bdom`), `DWLabel` (the block's text,
    lines separated by `\n`), `DWLineGap` (mm).

## Pens

- **FountainPen**: Nebo's filled outline is on average 0.72 × the nominal width
  wide, nearly independent of pressure. Lines and arcs use the nominal width.
- Strokes with no colour style: **assumption** — the default pen of
  `style.css` `.smartpen` (black, 0.625 mm).
- **Highlighter**: a `.STYLE` with only a translucent colour (alpha `66`), no
  width or brush. `style.css` `.component-brush` =
  `-myscript-pen-brush: Highlighter; -myscript-pen-width: 5.0`. Shape: a
  **chisel tip** — the area swept by a 5 mm segment tilted 20° from vertical,
  top to the right (bands measure 4.7 mm high = 5 × cos 20°; band starts are
  slanted 20°). Drawn **under the ink**. The tilt was measured on screen
  (**assumption** for exported PDFs). Some light highlighter colours look darker
  on screen in dark mode than their stored colour (**assumption**: Nebo adapts
  them for display).

## page.bdom

Binary DOM: magic `BDOM 00 02`, a string table (`u32 length + bytes`, repeated),
then the tree, from the first `ff 03`:

| Bytes                               | Meaning                                         |
|-------------------------------------|-------------------------------------------------|
| `ff 03 <u32 name> <u32 namespace>`  | Opens an element; its attributes follow         |
| `00 <u32 name> <u8 type> <value>`   | Attribute (see types below)                     |
| `ff 01 <u32 length> <UTF-8>`        | Text node; **it also closes its element**       |
| `ff` (not followed by `01`/`03`)    | Closes the current element                      |

Attribute types: `01`/`02` string (`u32 length` + UTF-8), `03` no value,
`04` u64, `05` f64, `06` u8, `07` u32, `08` i32, `09` i64, `0a` f32.
Names are indices into the string table.

### Images

The file name `ImageId….png|jpg` followed by `width`, `height`, `x`, `y`,
`mimeType`, `id`, `transform` (an id `trNNN`). The element with that id holds
`a`…`f` (f64). Final placement = matrix · rectangle.

### Recognized text

`content > activeArea > textField(id = "Text<id>")`, with `conf(bundle =
"<lang>_<REGION>")`, `input` and `textResult`:

- `text > textCandidate > word(ref, selected)`: the chosen words, in order.
  Spaces and line breaks are "words" too.
- `wordSegmentList > wordSegment(range) > wordCandidate[selected] > char(ref, selected)`.
- `charSegmentList > charSegment(range, line) > charCandidate(nrs)[selected] > "x"`
  (`nrs` = score).
- `lines > line(y, a, h)`: `y` = **baseline in mm**, `a` = angle (always 0 in
  the files examined), `h` ≈ x-height.

Ranges in text form: `[12:0,14:37$]` = stroke 12 point 0 to stroke 14 point 37
(with `$`, the last point, inclusive); `U` joins parts; `]a:p,b:q[` is empty (a
space or a line break). Point positions can be fractional (`105.5`). Strokes are
`ink.bink` sids. `analyzerField` holds a separate layout analysis and
`shapeField` the recognized shapes.

## Nebo's text layer in its PDF exports

- Font `/Roboto`, Type0 Identity-H, embedded CIDFontType0 (CFF), **CID = Unicode
  code point**, identity ToUnicode. As a consequence Nebo omits characters
  outside the BMP (emoji the recognizer sometimes produces) and characters with
  combining marks (`x̅`).
- One `BDC /Span <</MCID n /Lang (xx-YY)>>` per block; one `Tf` size per block;
  `3 Tr`; **one `Tm` per character**: `sx 0 0 1 x y Tm`, y = baseline,
  x = start of the character, sx × advance × size = its width. Spaces use sx = 1.
- Size (pt) = last `.STYLE font-size` (mm) covering the block's first stroke,
  × 72 / 25.4 — equal to `DWLineGap / line-height`.
- Horizontally, characters of a word touch: each boundary lies halfway through
  the gap between the inks of two neighbouring characters; the word extends
  ≈ 0.25 mm beyond its ink on each side.
- Blocks are ordered by their **lowest sid** (not by `page.bdom` order).
- On some pages Nebo writes widths ≈ 0.002 × the normal value (characters
  ~0.02 pt wide), so their text extracts letter by letter. Apparently a Nebo bug.

## nebo's text layer

- Embedded 272-byte TrueType whose only glyph is a box (descent to ascent), and
  its own ToUnicode: one CID per distinct character string, so any Unicode works,
  combining sequences included. **pdfium ignores glyphs without an outline**: with
  an empty glyph, Chrome sees no text at all.
- Per character `Tz` (width) + `Tj`; one `Td` at the start of each word (a `Tj`
  advances exactly its width). Same result as Nebo's `Tm` per character, at half
  the size.
- Baseline: the recognized line, shifted with the ink if the block was moved
  after recognition. **Assumption**: if it ends up more than 6 mm from the centre
  of its ink (≈ 2 % of lines in the files examined), it is put 1.6 mm below the
  ink centre.
- Emoji outside the BMP are dropped, like Nebo; combining sequences are kept.

## Verification

Against PDFs exported by Nebo for the same pages:

- Strokes: same number as paths in the PDF, all within 0.25 mm; colours 100 %
  identical; lines within 0.01 mm; image placement exact; 0.4–0.7 % of pixels
  differ (constant vs variable stroke width).
- Text layer: same text except emoji, combining marks and some spaces; character
  edges within 0.53–0.64 pt on average of Nebo's (pypdfium2); pdfplumber words
  within ~0.1 pt; identical poppler word boxes; search with accents and symbols
  works; the layer changes no pixel; about +7 % file size.

## Open questions

- Typeset (converted) text and typeset maths are not decoded yet.
- To confirm against a Nebo PDF export: the default pen, the highlighter tilt and
  colours, baselines far from their ink.
