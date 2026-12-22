# ohsPluginFramework

Plugins in libraries (`.dll`, `.so`) for Free Pascal and Lazarus applications built on
[Fresnel](https://gitlab.com/freepascal.org/lazarus/fresnel). A plugin can add:

- buttons with glyphs to an **ohsRibbon**: in groups, on contextual tabs and in the quick access toolbar
- buttons, toggles and separators to a **toolbar**
- items to a **menu** or context menu
- **panels of controls** (label, button, edit, memo, check box, combo box, groups and rows) to an area of the host
- **columns** to an **ohsMultiGrid** or to the table of an **ohsGantt** chart

It hears about the selection, and every command it runs gets the context of the moment, such as the
selected activity.

It can also work in a **canvas** of its own in a window: see [A canvas to work in](#a-canvas-to-work-in-level-4).

It builds with FPC 3.2.2 for Windows (i386-win32) and Linux (x86_64-linux); macOS is prepared but
untested (see [Platforms](#platforms)). Fresnel, ohsRibbon, ohsMultiGrid and
ohsGanttComponents are expected next to this repository, with the Fresnel changes those packages need.

## How it works

A plugin never creates a host control. Host and plugin each have their own RTL, memory manager and
class types, so a Fresnel object cannot safely cross the library boundary. Instead the plugin
**describes** what it wants through COM-style interfaces in `ohs.plugin.api`, and the host **builds**
the real controls:

```
 plugin library                         host program
 ─────────────────                      ──────────────────────────────────────────────────
 TOhsPlugin  ── IOhsPlugin ──────────►  TOhsPluginManager   loads libraries, life cycle
 TOhsCommand ── IOhsCommand ────────►   TOhsUIRegistry      keeps every contribution
             ◄── IOhsHost / IOhsUI ──   TOhsPluginSite      one per plugin, tags what it adds
             ◄── IOhsPanel/IOhsControl  adapters            build the controls:
                                          TOhsRibbonAdapter      ribbon:…  ribbon.quick:  ribbon.context:…
                                          TOhsToolBarAdapter     toolbar:<id>
                                          TOhsMenuAdapter        menu:<id>
                                          TOhsPanelAdapter       panel:<id>
                                          TOhsMultiGridAdapter   grid:<id>
                                          TOhsGanttAdapter       gantt:<id>
```

What crosses the boundary: interfaces with `stdcall` methods, UTF-8 `PAnsiChar` strings, `Integer`
and `LongBool`. Each object is freed by the module that made it. No exception crosses: the helpers
and the registry catch them. The helpers tell the host what they caught through `IOhsHost.Log`: a
line that starts with `OHS_LOG_EXCEPTION` (`Exception: <class>: <message>`), then `Where: ...` and the
plugin's call stack, each once (`OhsReportException`). A host sees them on `TOhsUIRegistry.OnLog`.

A plugin built on `ohs.plugin.api` and `ohs.plugin.helpers` links only the FCL. The demo plugins are
about 450 KB.

### Locations

Where a contribution goes is a string, `'<kind>:<target>[/<path>]'`. The host decides which exist by
registering adapters.

| Location | Adapter | What appears |
| --- | --- | --- |
| `ribbon:<Tab>/<Group>` | `TOhsRibbonAdapter` | A ribbon button; tab and group are made when missing |
| `ribbon.quick:` | `TOhsRibbonAdapter` | A button in the quick access toolbar |
| `ribbon.context:<Context>/<Tab>/<Group>` | `TOhsRibbonAdapter` | A button on a contextual tab; the host shows it with `SetContextVisible` |
| `toolbar:<id>` | `TOhsToolBarAdapter` | A `TButton` (or separator) in a container `TDiv` |
| `menu:<id>` | `TOhsMenuAdapter` | A `TMenuItem` under a menu item, such as the `Items` of a `TPopupMenu` |
| `panel:<id>` | `TOhsPanelAdapter` | A `TGroupBox` of controls in a container |
| `window:[<w>x<h>][,free]` | `TOhsWindowAdapter` | A panel in a window of its own (a Fresnel dialog form); `OHS_EVT_CLOSE` when the user closes it. The host waits until it closes, unless `,free` is given (level 4). One that is waited for stays above the plugin's window it is opened from |
| `tab:<id>` | `TOhsTabAdapter` | A panel on a page of its own of a `TPageControl`, named by its caption |
| `grid:<id>` | `TOhsMultiGridAdapter` | A column on a `TohsMultiGrid` |
| `gantt:<id>` | `TOhsGanttAdapter` | A column on the table of a `TohsGanttChart` |

Commands and columns for a location that does not exist yet are kept and appear when the host
registers its adapter, for example when it builds a second grid later. A panel needs its location
now. `IOhsUI.HasLocation` tells a plugin what the host offers.

Contributions to one place are sorted by the `aOrder` the plugins give, then by arrival. Separate
plugins that sort the same way stay in a fixed order, because libraries load in file name order.

### Context and events

When a command runs, the registry builds an `IOhsContext`: `location`, plus what every adapter knows.
The Gantt adapter adds the selected activity (`activity.code`, `activity.name`, `activity.duration`,
`activity.start`, `activity.finish`, `activity.totalfloat`, `activity.critical`,
`activity.milestone`); the grid adapter adds `grid` and `row`. Hosts can add their own keys with
`TOhsUIRegistry.OnGetContext`, `TOhsMultiGridAdapter.OnRowContext` or
`TOhsGanttAdapter.OnActivityContext`.

A column's cell provider gets the same keys for its row. Plugins subscribe to `selection`, which the
grid and Gantt adapters publish, or to any event a host publishes with `TOhsUIRegistry.Publish`.

## Host

Add the packages you need: `ohspluginframework_fresnel` and, as needed, `_ribbon`, `_multigrid`
and `_gantt` (each pulls in the core package `ohspluginframework`).

```pascal
uses ohs.plugin.api, ohs.plugin.registry, ohs.plugin.manager,
  ohs.plugin.fresnel.common, ohs.plugin.fresnel.panels, ohs.plugin.fresnel.ribbon,
  ohs.plugin.fresnel.gantt, ohs.plugin.fresnel.windows;

Stylesheet.Text := MyCSS + cOhsPluginCSS;      // default look of toolbars and panels

Registry := TOhsUIRegistry.Create;
Registry.Info.Values[OHS_HOST_NAME] := 'My planner';
Registry.OnMessage := PluginMessage;           // IOhsHost.ShowMessage

Registry.RegisterAdapter(TOhsRibbonAdapter.Create(Ribbon));
Registry.RegisterAdapter(TOhsToolBarAdapter.Create('main', ToolBarDiv));
Registry.RegisterAdapter(TOhsMenuAdapter.Create('gantt.context', GanttPopup.Items));
Registry.RegisterAdapter(TOhsPanelAdapter.Create('side', SideDiv));
Registry.RegisterAdapter(TOhsWindowAdapter.Create(Self));         // window: panels, in dialog forms
Registry.RegisterAdapter(TOhsTabAdapter.Create('details', Pages));  // tab:details, pages of a TPageControl
Registry.RegisterAdapter(TOhsGanttAdapter.Create('main', Chart));  // after setting Chart's own events

Plugins := TOhsPluginManager.Create(Registry);
Plugins.LoadFromDirectory(ExtractFilePath(ParamStr(0)) + 'plugins');
```

On closing: free the manager first (it unloads the plugins while their controls still exist), then
the adapters, then the registry, then let the form free its controls. `TOhsPluginManager.AddPlugin`
adds a plugin compiled into the host, which goes through the same steps without a library.

Licensed plugins: a library sold on its own exports `OhsPluginProduct` (`OHS_PLUGIN_PRODUCT`) as well, a
`function: Integer; stdcall` giving the product number of its licence. Set `Plugins.OnLicense` to check
that licence: the manager asks it before it calls the entry point, and unloads the library again when the
answer is no (the reason goes to `LastError` and `OnError`). Without `OnLicense` every library loads.
`TOhsLoadedPlugin.Product` says which product a loaded plugin is for. The plugin should check its licence
again itself, in `DoInitialize`: the host's check keeps an unlicensed plugin out, it does not protect it.

## Plugin

A library that requires only the package `ohspluginframework`:

```pascal
library myplugin;
{$mode Delphi}{$H+}
uses ohs.plugin.api, ohs.plugin.helpers, SysUtils;

type
  TMyPlugin = class(TOhsPlugin)
  private
    procedure Report(Sender: TOhsCommand; const aContext: IOhsContext);
    function Status(const aRow: IOhsContext; const aField: string): string;
  protected
    procedure DoInitialize; override;
  end;

procedure TMyPlugin.DoInitialize;
var
  lCmd: TOhsCommand;
begin
  lCmd := TOhsCommand.Create('my.report', 'Report', Report);
  lCmd.LoadGlyphPNG(IncludeTrailingPathDelimiter(OhsStr(Host.GetInfo(OHS_HOST_PLUGINDIR))) + 'report.png');
  AddCommand('ribbon:Plugins/My tools', lCmd, OHS_SIZE_LARGE);
  AddCommand('toolbar:main', lCmd);
  AddColumn('gantt:main', 'Status', 'status', 80, Status);
end;

procedure TMyPlugin.Report(Sender: TOhsCommand; const aContext: IOhsContext);
begin
  ShowMessage('Selected: ' + OhsContextValue(aContext, OHS_CTX_ACTIVITY_CODE));
end;

function TMyPlugin.Status(const aRow: IOhsContext; const aField: string): string;
begin
  Result := OhsContextValue(aRow, 'activity.critical');
end;

function OhsPluginEntry(aApiVersion: Integer; out aPlugin: IOhsPlugin): Integer; stdcall;
begin
  aPlugin := nil;
  if aApiVersion <> OHS_PLUGIN_API_VERSION then
    Exit(OHS_E_API_VERSION);
  aPlugin := TMyPlugin.Create('com.example.my', 'My plugin', '1.0');
  Result := OHS_OK;
end;

exports OhsPluginEntry name 'OhsPluginEntry';
begin
end.
```

- `TOhsCommand` kinds: `OHS_CMD_BUTTON`, `OHS_CMD_TOGGLE` (flips `Checked` before `OnExecute`) and
  `OHS_CMD_SEPARATOR`. After changing `Caption`, `Enabled`, `Checked`, `Visible` or the glyph, call
  `Changed`.
- Glyphs are PNG bytes: `SetGlyphPNG` from a constant array (see `demo\fresnel\icons\make-icons.ps1`,
  which writes them as an include file) or `LoadGlyphPNG` from a file. 32×32 works for every size.
- Panels: `AddPanel('panel:side', 'Caption', Panel)`, then `Panel.AddControl(OHS_CTRL_EDIT, 'id', 'placeholder')`.
  `OHS_CTRL_GROUP` and `OHS_CTRL_ROW` return a control whose `AsPanel` takes more controls.
  `OHS_CTRL_LIST` is a list to pick from; `OHS_CTRL_TABLE` a read-only table filled with `SetItems` (rows
  apart by #10, cells by #9, the titles first; a title starting with `>` aligns right), where a click picks a
  row (`GetItemIndex`, `GetText`, `OHS_EVT_CHANGE`).
  `OHS_CTRL_CHART` draws bars by period, filled with `SetItems`: a line per period, its bars' heights as
  shares from 0 to 1 apart by #9 (the first bar strong, the others lighter).
  Labels in a row of a group share a width, and groups side by side in a row share the row. A group alone
  in a row keeps the width and height of what is in it.
  `Panel.SetEvents` gets clicks and changes of all of them.
- `DoFinalize`: let go of every host interface you keep (panels, controls). The host removes what
  you added.
- Data and fields: see below. `Data` and `Fields` are nil on a host that has none.
- A plugin sold on its own: export `OhsPluginProduct` too (see Host), and check the licence again in
  `DoInitialize`; raise there to stop, and the manager unloads the plugin with the message as the reason.

## Data and fields

A host may lend its data to plugins and take fields from them. Both came after the first version of
the API and are asked for, so a plugin also runs on a host without them:

| Interface | What |
| --- | --- |
| `IOhsDataAccess` | Record sets by name: read-only tables of text and numbers, copied when opened |
| `IOhsFields` | Fields a plugin adds to the records of a record set, which the host shows with its own |

```pascal
// host: register what it lends, and listen to the fields
Registry.Data.RegisterRecords('activities', ActivityRecords);  // function(const aFilter: IOhsContext): TOhsRecords
Registry.Data.OnCheckField := CheckField;          // refuse keys the host has
Registry.Data.OnFieldsChanged := FieldsAddedOrRemoved;
Registry.Data.OnValuesChanged := ShowFieldsAgain;
Registry.Data.DataChanged;                         // after each change: the version goes up

function TMyHost.ActivityRecords(const aFilter: IOhsContext): TOhsRecords;
begin
  Result := TOhsRecords.Create('activities', ['code', 'duration'], [OHS_VALUE_TEXT, OHS_VALUE_NUMBER]);
  for i := 0 to Count - 1 do
  begin
    Result.AddRecord(i);                           // its record number, which fields get
    Result.Put('code', Codes[i]);
    Result.PutNumber('duration', Durations[i]);
  end;
end;

// plugin: read, and add a field
lReader := TOhsRecordReader.Create(OpenRecords('activities', ['code', 'A100']));
AddField('activities', 'my_twice', 'Twice', OHS_VALUE_NUMBER, 60, TwiceText, TwiceValue);
```

- Values have a kind: `OHS_VALUE_TEXT`, `_NUMBER`, `_DATE` (a `TDateTime` as a Double, text
  `yyyy-mm-dd`) and `_BOOLEAN` (0 or 1, text `true` or `false`). Numbers are written with a point.
- A filter is pairs of names and values: a name that is a field keeps the records with that text
  (ignoring case); any other name is a parameter the record set may read.
- A record set is a copy. `DataVersion` goes up with each `DataChanged`, so a plugin can keep what it
  worked out until the version changes.
- A field provider gets the record number (`GetRecordNumber`) of a record, a number of decimals
  (-1 for as it comes), and may write totals (`GetTotalText`, '' to leave it to the host).
- A key another plugin has is refused, and so is any key `OnCheckField` refuses. A plugin's fields go
  when it is unloaded.
- `IOhsStore` keeps JSON values of a plugin's own in the host's document: `StoreValue` and `StoredValue`
  in the helpers; the host answers through `Data.OnGetValue` and `Data.OnSetValue`, and may refuse a key.
- `IOhsDataWrite` changes the host's records: `WriteRecords(aRecordSet, aChange)` with a JSON change in
  the form the host documents, one edit each (the host answers through `Data.OnWrite`), and
  `SetKeyOptions` marks a key of the store as progress (`OHS_KEY_PROGRESS`, `Data.OnKeyOptions`).
- A host with a document may publish `project.opened`, `project.changed` and `project.scheduled`, with
  `data.version` in the context.
- `IOhsSeries` puts a series of amounts by period under the bars of an ohsGantt chart (`gantt:<id>`):
  `AddSeries`, `ShowSeries` and `SeriesChanged` in the helpers. The chart asks the plugin's
  `IOhsSeriesProvider` for the periods of its zoom (`OHS_PERIOD_*`) and the days it shows; the answer is
  text (`OhsSeriesLine`, `OhsParseSeries`). One shows at a time, in place of the chart's own
  `OnSeries`, which comes back when it is taken away.
- `IOhsPreferences` keeps a plugin's preferences for the user, apart from any document (such as a choice
  made last time): `Preference` and `SetPreference` in the helpers, JSON text by key. The host keeps them by
  the plugin's id, answering through `OnGetPreference` and `OnSetPreference` of the registry.
- `IOhsClipboard` puts data on the clipboard in the formats the plugin made: `PutClipboard` in the helpers with a
  `TOhsClipboardData` (text, SVG, PNG, EMF, PDF). The host answers through the registry's `OnClipboard`;
  `OhsPutClipboard` (ohs.plugin.clipboard) does it on Windows; elsewhere it answers that it cannot.
- `IOhsPagePictures` has the host make pictures of scene pages (`TOhsScenePages`), drawn as it prints them:
  `ExportPicture` writes one as PNG or SVG, and `CopyPage` puts one on the clipboard. The host answers through
  `OnExportPicture` and `OnCopyPage` of the registry.
- `OHS_EVENT_BATCH` comes in a batch run when the host has done its own work and before it saves. A plugin then does
  what its options ask for, and tells with `ReportProblem` (`IOhsBatchReport`) what went wrong: what, where, why and
  how to put it right. The host answers through the registry's `OnBatchProblem`.
- `IOhsDialogs` asks the user for a file to save to or to open: `FileDialog` in the helpers, '' when
  cancelled; the plugin reads or writes the file itself. The host answers through the registry's
  `OnFileDialog`; `TOhsFresnelFileDialogs.FileDialog` (ohs.plugin.fresnel.common) shows Fresnel's dialogs.

## A canvas to work in (level 4)

`OHS_CTRL_CANVAS` shows a scene the user works in: items with an id, each drawn with shapes, in millimetres with y
going up. The host draws, zooms, pans and finds what is under the mouse; the plugin hears of the mouse and the keys
with the id of the item, decides what a drag does, and sends the items that changed. `ohs.plugin.scene` writes
scenes and reads events; the comment *Canvases* in `ohs.plugin.api` has the whole form.

```pascal
FControl := Panel.AddControl(OHS_CTRL_CANVAS, 'board', '');
FCanvas := OhsCanvasOf(FControl);                  // nil on a host without a canvas
Scene := TOhsSceneBuilder.Create(True);            // True: a whole scene, False: changes
Scene.Layer('grid', True);                         // locked: seen, not picked
Scene.Layer('content');
Scene.Style('bar', '#1F3864', 0.18, '#8FB4E3');
Scene.BeginItem('e1', 'content', 0, 'l r');        // two grips
Scene.Rect('bar', 20, 20, 60, 8);
Scene.EndItem;
Problem := OhsStr(FCanvas.SetScene(POhsChar(UTF8String(Scene.AsText))));
```

- A wrong scene changes nothing, and `SetScene` says what is wrong with it.
- A style takes a pattern for its line: `'1110'` dashes, `'10'` dots, `'111010'` both.
- `LastItem` is what the item ended last says. Keep it: when it says the same the next time, `DropLastItem` leaves it
  out, so only what changed is sent.
- Events: `OHS_EVT_MOUSE`, `_KEY`, `_WHEEL`, `_DBLCLICK`, `_CONTEXT` (call `ShowMenu` during it) and `_MENU`;
  `OhsParseCanvasEvent(OhsStr(Control.GetText))` reads one.
- `Select` marks items and shows their grips, `SetOverlay` draws guides, snap marks, a rubber band and a text over
  the scene, and `Zoom`, `SetView` and `ScrollTo` move the view.
- Other controls of level 4: `OHS_CTRL_COLOUR`, `OHS_CTRL_TREE` and `OHS_CTRL_PROPERTIES`, a list of properties
  to edit (`ohs.plugin.properties` writes and reads it). In a row with a canvas, the canvas takes the room they leave.
- A print source made with `TOhsScenePages` gives its pages as scenes, each on paper of its own size, without
  anything of the host around it. `Clip` cuts an item off at a box, such as a part of a drawing in a frame, and `Link`
  makes a box of the page lead to an address in the PDF.

The framework has no drawing engine of its own for this. A host sets `OhsCanvasClass`
(ohs.plugin.fresnel.canvas) to its own descendant of `TOhsCanvasView`; without one, `AddControl` gives nil. It may
set `OhsColourClass` too, for a colour picker instead of a plain field.

Level 5 gives a window of a plugin a ribbon and two parts side by side:

```pascal
Ribbon := Panel.AddControl(OHS_CTRL_RIBBON, 'ribbon', '');
Group := Ribbon.AsPanel.AddControl(OHS_CTRL_GROUP, '', 'Edit/Tools');      // '<tab>/<group>'
Button := Group.AsPanel.AddControl(OHS_CTRL_CHECKBOX, 'tool.bar', 'Bar'); // a toggle button
if Supports(Button, IOhsControlLook, Look) then
begin
  Look.SetSize(OHS_SIZE_MEDIUM);
  Look.SetGlyph(Png, PngSize, OHS_GLYPH_PNG);
end;
Split := Panel.AddControl(OHS_CTRL_SPLIT, 'split', '');
Split.AsPanel.AddControl(OHS_CTRL_CANVAS, 'canvas', '');        // the first: at the left
Split.AsPanel.AddControl(OHS_CTRL_PROPERTIES, 'properties', ''); // the others: at the right
Split.SetChecked(False);                                          // hides the part at the right
```

- A group of a ribbon takes buttons, toggle buttons (`OHS_CTRL_CHECKBOX`), combo boxes, edits and labels.
- The ribbon is made by the kit in `OhsPanelRibbon` (ohs.plugin.fresnel.panels), which the unit ohs.plugin.fresnel.ribbon
  sets. Without it a ribbon is a row of captioned groups with ordinary buttons and check boxes.
- `SetText` of a split sets the width of the part at the right in pixels; the user drags the bar between the parts.
- A host before level 5 gives nil for both kinds: a plugin can fall back to rows.
- The panel of a window has `IOhsControlLook` as well: its glyph (a PNG) is the icon at the top left of the window,
  such as `OhsSetPanelGlyph(Panel, 'Calendars.png')`. The framework hands it to the host through
  `TOhsWindowAdapter.OnIcon`, as each window opens (with no glyph) and when the plugin gives one: only the host knows
  the system's window, so it draws the icon.

## Demo

`demo\fresnel` has a host with a ribbon, a toolbar, a Gantt chart with a context menu, and a side
area, and two plugins:

- `hello`: a button on the ribbon, quick access toolbar and toolbar; a toggle that shows and hides a
  column; a context menu item; a side panel that follows the selected activity and stores notes,
  shown in a Note column.
- `floatcheck`: a Float status column, a ribbon button, a context menu item and a button on the
  contextual tab *Activity tools*, which the host shows while an activity is selected.

The Home tab of the demo unloads and loads the plugins again.

## Build

On Windows:

```powershell
.\build.ps1
```

On Linux and macOS:

```bash
./build.sh
```

Both build the five packages, the plugins, the demo and the tests, run `test/testframework` and the
demo's `--selftest`, and must end with `BUILD OK, TESTS PASSED`. They register the packages in a
Lazarus configuration of their own under `out/`, not in the one of the IDE (`build.ps1` takes
`-LazarusConfig` to use yours). The demo is `demo/fresnel/out/<cpu>-<os>/ohsplugindemo`, with the
plugins in `plugins/` beside it: `hello.dll` on Windows, `libhello.so` on Linux, `libhello.dylib` on
macOS. The manager loads whatever has the platform's library extension.

`build.sh` expects the libraries in `../../lazarus_libraries` as on Windows; set `LIBS_DIR` (or
`FRESNEL_DIR`, `RIBBON_DIR`, `MULTIGRID_DIR`, `GANTT_DIR`) when they are elsewhere. Without a
display it skips the demo self test.

`ohsplugindemo --capture=shot.png --tab=Plugins` writes a screenshot.

### Platforms

| Target | Status |
| --- | --- |
| i386-win32 | Built and tested: FPC 3.2.2, Lazarus 4.8 |
| x86_64-linux | Built and tested: FPC 3.2.2, Lazarus 4.4, GTK3, in WSL with WSLg |
| macOS (x86_64, aarch64) | Not built or tested yet. Fresnel uses Cocoa with Skia there and does not ship `libsk4d.dylib`: build one and point `SKIA_LIB` at it |

## Limits

- ohsRibbon cannot remove items, groups or tabs. When a plugin is unloaded its ribbon buttons are
  hidden and disconnected, and groups and tabs the adapter made are hidden once empty; loading the
  plugin again reuses them. A `RemoveItem`/`RemoveGroup` in ohsRibbon would let the adapter free them.
- Fresnel has no toolbar control and cannot insert a child at a position, so the toolbar is a `TDiv`
  styled by `cOhsPluginCSS`, and plugin buttons keep their order by being moved to the end.
- Plugins and host must use the same `OHS_PLUGIN_API_VERSION`.
- All calls happen on the UI thread.
- macOS is untested, see Platforms. The framework itself has no platform-specific code: libraries
  load through `dynlibs`, and the plugin API is the same on every platform.
- Delphi is no longer supported: the previous `TPlugInFramework` demos for Delphi were removed.
