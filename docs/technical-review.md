# Folio technical review

15 December 2026 · [Beta 9 baseline](https://github.com/bip-krishna/mkdir/releases/tag/v1.0.0-beta.9) · [Changes in beta 10](https://github.com/bip-krishna/mkdir/compare/v1.0.0-beta.9...v1.0.0-beta.10)

## Summary

The highest-impact finding was a race between a Google Drive refresh and a completed save. It could put old content back on the bookshelf and on disk. The review also found an interrupted-upload case, extra blank sections on Free Canvas, expensive work during erasing and saving, and graph interaction problems. Beta 10 addresses these without changing the notebook format or requiring a migration.

The review covered the Swift app, local storage and sync queues, PDF import and export, Apple Pencil input, navigation, handwriting recognition, plotting, tests and the release workflow. The findings below distinguish reproductions from source inspection and synthetic measurements.

## Reproduced failures

| Impact | How to reproduce on beta 9 | Fix and evidence |
| --- | --- | --- |
| High · newer local edits can disappear | Start downloading a notebook, rename and save it in another window, then allow the original download to finish. The remote title stayed new while the local file reverted. | [Library](../Folio/Library.swift) checks the original account, file, baseline and revision again after downloading. [DriveNotebookTests](../FolioTests/DriveNotebookTests.swift) checks both the live title and a fresh read from disk. |
| High · manual upload can finish one revision behind | Pause automatic uploads, interrupt the first acknowledgement, edit again, reopen and press **Upload changes now**. Only the first revision was acknowledged. | PDF and notebook saves share the same completion path. The retry reuses the existing Drive ID and continues through the requested revision. The test checks that only one file was created and auto-upload stays paused. |
| Medium · a diagonal stroke adds a blank section | Draw a sparse diagonal from (530, 650) to (790, 880) in paper coordinates. A rectangle around the line touched four sections while the stroke crossed three. | [NotebookCanvas](../Folio/NotebookCanvas.swift) clips line segments against each section. [CanvasContinuityTests](../FolioTests/CanvasContinuityTests.swift) checks the three coordinates, common stroke ID, original points and crossing a negative vertical coordinate. |
| Medium · two valid function powers fail | Plot `y = log2(x)^2` or `v = log10(t)²`. The power parser missed a function name ending in a digit. | [MathCalculation](../Folio/MathCalculation.swift) keeps the function name with its argument. [MathEquationTests](../FolioTests/MathEquationTests.swift) verifies the plotted values 9 at 8 and 4 at 100. |

## Responsiveness and interaction

**Eraser.** In a local macOS Debug build, a blank-space hit test over 1,000 pressure-sensitive strokes took a median **72.6 ms before** and **3.9 ms after** the change. Each figure is the median of three passes. The test used a synthesized page with 80 points per stroke, a two-point nib, and a miss at (32, 723). [Paper](../Folio/Paper.swift) now checks a padded bounding box before building smoothed pressure paths. The detailed test still runs for nearby marks. PencilKit strokes use their own hit test. This measures one CPU operation on a Mac. It does not establish an iPad frame rate or Pencil latency.

**Saving.** The same page encoded to 2,363,014 bytes. The routine 350 ms autosave now encodes its immutable snapshot away from the main actor. The encoding itself remained expensive. A cancellation check and serialized file replacement protect newer edits, renames, immediate saves and deletions. [AutosaveTests](../FolioTests/AutosaveTests.swift) reopens the library after rapid edits. Immediate saves on backgrounding, explicit flush and sync checkpoints still prioritize durability and can pause on large notebooks.

| Local measurement | Before, median | After, median | What changed |
| --- | ---: | ---: | --- |
| Eraser miss | 72.6 ms | 3.9 ms | Skip pressure-path construction for distant strokes |
| JSON encoding | 97.2 ms | 104.4 ms | Routine encoding can run while the UI responds |
| Atomic file write | 1.6 ms | 1.7 ms | Still serialized with the final cancellation check |

For a comparable measurement, use a Debug macOS test on Apple silicon and time each operation separately with a monotonic clock. Use the same 80-point sinusoidal path with pressure 0.5 for each mark, offset the marks across the upper 630 points of the page and verify zero hits on the miss. These small samples describe local CPU costs only. They are unsuitable as fixed timing thresholds in CI.

**Scrolling and writing.** Blank Free Canvas sections used to accumulate along the entire route. They now stay within the current drawing window, plus the active typing location. A 500-step test retained at most four placeholders for a three-section window and one caret. Existing pages and their shared stroke IDs remain intact. New sections in a Midnight notebook use dark paper even when a stroke reaches beyond the prepared area. Moving the input surface within a fully written window skips a redundant scan of every page. The page rail loads thumbnails on demand. PencilKit capture remains bounded to the viewport with overscan.

**Graphs and OCR.** Source inspection showed that the full graph inspector used the pinch location while inline graphs always zoomed around the center. [PlotTouchGesture](../Folio/PlotTouchGesture.swift) now uses the touch midpoint in graph coordinates, accounting for the Free Canvas offset and preceding drag. [LiveMathTests](../FolioTests/LiveMathTests.swift) checks an off-center point, overlapping annotations, undoable edits and stored plot placement. Cancelled recognition jobs skip extra OCR passes when possible. A Vision request already running can still finish.

The iPad UI run exposed a small drift on a centered pinch after the new anchoring logic was introduced. Folio now ignores rounding noise within half a display point of the center. An editor screenshot also showed the expand button detached from the graph. [Editor](../Folio/Editor.swift) lays out controls from the same page origin. [MathNotesFlow](../FolioUITests/MathNotesFlow.swift) checks both the graph center and alignment of the button with the upper-right corner after a drag and pinch.

**Library and editing.** The bookshelf reuses its date order for recent notes. Cloud Files filters once per body update and loads notebook rows lazily. OAuth configuration is read once from the app bundle. Inline text fields avoid reapplying identical fonts and colors as the caret moves. Removed redundant geometry and text-capacity helpers and duplicate sync completion logic. Legacy ink, page text and generated math recovery remain in use by older notebooks.

## Data integrity and release checks

**What gets saved.** Folio first saves a local notebook snapshot. For a linked PDF or an opted-in Drive notebook, [Library](../Folio/Library.swift) schedules a separate save, normally after two seconds. It writes a pending copy to disk before contacting the provider. The provider’s acknowledgement advances the saved revision. Restarting can replay a pending copy without losing edits that arrived later.

**Where conflict detection applies.** [LinkedPDF](../Folio/LinkedPDF.swift) compares the current file and the saved digest inside a coordinated write. [GoogleDrive](../Folio/GoogleDrive.swift) compares the remote digest before updating the existing file ID. It sends an `If-Match` header when a strong entity tag is available and checks the returned checksum when provided. Without that tag, a different client could change the file between comparison and upload. The controlled tests cannot rule out that race in a live session.

- [NotebookValidationTests](../FolioTests/NotebookValidationTests.swift) exercises a local file with duplicate page IDs and a Drive file with an invalid graph range. The loader leaves the damaged local file untouched and continues opening other books. Pages may share a stroke ID across a section boundary.
- [LinkedRenderingTests](../FolioTests/LinkedRenderingTests.swift), [PencilArtworkTests](../FolioTests/PencilArtworkTests.swift) and [SyncQueueTests](../FolioTests/SyncQueueTests.swift) exercise rotated pages, existing links, editable PDF annotations, repeated saves, conflict preservation and interrupted writes. The same-file Drive tests use controlled responses. No personal Drive files are needed.
- [DriveFilesTests](../FolioTests/DriveFilesTests.swift) sends a 5,000,001-byte test payload through a mock resumable upload, checks that the original Drive ID is used, compares the outgoing bytes and rejects a final receipt with a mismatched checksum.
- [The release workflow](../.github/workflows/release.yml) runs Mac unit tests. [The packaging script](../tools/package-release.sh) checks the two Mac architectures, app signatures where applicable, simulator and device targets, bundle metadata and checksums. The public device IPA is unsigned. A locally signed device installation is separate from that package.

## Xcode verification

Xcode 27.2 ran the tests with parallel testing disabled. The beta 9 baseline passed 64 Mac tests and 90 iPad simulator tests. The table covers the beta 10 review. Counts on different platforms include shared test cases.

| Target | Result | Coverage |
| --- | --- | --- |
| iPad Pro 11-inch (M5) simulator, iPadOS 27.2 | 100/100 passed in the final run | 82 unit and integration tests, 18 UI tests. Covered [inline graph gestures](screenshots/ipad-inline-graph.png), undo and reopen, ink continuity, the toolkit, scroll and zoom, math, PDF selection and notebook sync controls. |
| iPhone 17 simulator, iOS 27.2 | 88/88 passed in the final selection | 82 unit and integration tests plus 6 UI tests for the library, brush and lasso tools, inline text, Cloud Files and PDF selection. The iPad-specific Pencil and math flows ran on iPad. |
| Apple silicon Mac, macOS 27.0 | 74/74 unit and integration tests, 6/6 UI tests across runs | Covered native ink storage and rendering, the shelf, brush and lasso tools, typing, reopening, Cloud Files and a real file-picker round trip with a disposable local PDF. |
| iOS device target | Signed build passed strict signature verification | The physical iPad ran the requested beta 9. Beta 10 was built for hardware and tested on simulators. |

An earlier iPad run caught the centered pinch drift. It also timed out waiting for a fifth stroke during a simultaneous simulator boot. All five strokes were on disk. The final run passed without increasing the timeout and checked over 97% line coverage after reopening. Xcode reported a post-test simulator diagnostics collection warning, but the result bundle included the test counts and screenshots.

On Mac, the initial UI run was stopped during slow file-path entry. A single batch entry attempt timed out in XCTest. The final [picker test](../FolioUITests/PDFSyncFlow.swift) sends keystrokes to the focused app, checks the full path, edits the temp PDF, waits for the saved state and reads the original PDF back with PDFKit to verify the annotation. This test still took about five minutes on the review machine.

## Remaining release checks

| Priority | Risk | How to close it |
| --- | --- | --- |
| High | Live Drive consent, upload and cross-device conflicts depend on the configured account. | Use a disposable PDF with a known file ID, add ink, verify that same ID and reopen the remote file. Repeat with two signed-in devices editing a notebook and verify that the conflict preserves both versions. |
| High | The UI simulator cannot measure stylus latency or physically squeeze an Apple Pencil Pro. | On hardware, write across both axes, alternate between long strokes and small dots, scroll with a finger, pinch repeatedly, use squeeze and double tap, then reopen and compare the result. |
| Medium | A large library still decodes on launch. Some explicit saves and Mac PDF annotation work run on the main actor. | Profile cold launch, background flush and linked PDF save with a large multi-page notebook in Instruments. Compare frame hitches and peak memory on a supported iPad before changing storage. |
| Medium | Free Canvas exports its saved sections as separate PDF pages. Endless paper still captures each section independently. | Check the output in a PDF reader when a drawing spans sections. A single oversized PDF page and cross-section drawing in Endless mode would require separate product decisions. |
| Distribution | Device signing is temporary and public Mac builds are ad-hoc signed. | For wider distribution, validate a TestFlight build and a Developer ID signed, notarized Mac package on clean devices. |
