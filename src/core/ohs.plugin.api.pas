{ ohsPluginFramework - the binary interface between a host and its plugins.

  This is the only unit a plugin and a host must share. Everything that crosses the
  library boundary is declared here, and it is kept to what is safe across two
  separately compiled modules, each with its own RTL and memory manager:

  - COM style interfaces (reference counted; an object is always freed by the module
    that created it), with stdcall methods.
  - Strings are UTF-8 PAnsiChar. A string passed IN is only valid during the call;
    copy it if you need it later. A string RETURNED is owned by the object that
    returned it and stays valid until the next call on that same object.
  - Booleans are LongBool, numbers are Integer.
  - No Pascal classes, no AnsiString or dynamic arrays, no exceptions. An exception
    must never leave a method; the helpers in ohs.plugin.helpers catch them for you.

  A plugin never creates host controls. It describes commands, panels and columns,
  and the host builds them with the controls it uses (Fresnel, ohsRibbon,
  ohsMultiGrid, ohsGantt). That keeps plugins free of any UI library and lets the
  host change its UI without breaking them.

  Locations

  Where a contribution goes is a location string: '<kind>:<target>[/<path>...]'.
  The host decides which locations exist; a plugin can ask with HasLocation.
  The kinds the Fresnel adapters understand:

    ribbon:<Tab>/<Group>        a button in a ribbon group, tab and group made on demand
    ribbon.quick:               a button in the ribbon's quick access toolbar
    ribbon.context:<Context>/<Tab>/<Group>   a group on a contextual tab
    toolbar:<id>                a button on a toolbar the host registered as <id>
    menu:<id>                   an item on a menu (main or popup) the host registered
    panel:<id>                  a panel of controls inside a host area <id>
    grid:<id>                   a column on an ohsMultiGrid the host registered
    gantt:<id>                  a column on the table of an ohsGantt chart, or a series
                                under its bars (IOhsSeries)
    window:[<width>x<height>]   a panel in a window of its own, such as window:600x400;
                                Remove closes it, and OHS_EVT_CLOSE says the user did.
                                The host waits until it closes; not with ',free' behind
                                the size (level 4)
    tab:<id>                    a panel on a page of its own of a host's tabs <id>,
                                the page named by the panel's caption

  Unknown kinds are kept by the host and handed to an adapter registered later, so a
  host can add its own kinds without changing this unit.

  Data and fields

  A host may also lend its data and take fields, through two more interfaces of the
  IOhsHost a plugin gets. They came after the first version, so a plugin asks for them:

    if Supports(aHost, IOhsDataAccess, lData) then ...
    if Supports(aHost, IOhsFields, lFields) then ...
    if Supports(aHost, IOhsStore, lStore) then ...
    if Supports(aHost, IOhsDataWrite, lWrite) then ...
    if Supports(aHost, IOhsSeries, lSeries) then ...
    if Supports(aHost, IOhsTimers, lTimers) then ...
    if Supports(aHost, IOhsPrint, lPrint) then ...
    if Supports(aHost, IOhsClipboard, lClipboard) then ...

  IOhsDataAccess opens record sets by name ('activities', 'resources', ...): tables
  of text and numbers, a copy of the moment they were opened. Which record sets there
  are, and their fields, is the host's to say (GetRecordSets, and the record set
  itself). IOhsFields adds a field to the records of a record set: the host shows it
  with its own fields, so it can be a column, and be filtered, sorted and reported on.
  Both are read only: a plugin changes nothing through them. IOhsStore keeps values of a
  plugin's own (JSON by key) in the host's document, such as a project file; setting
  one is an edit of the document. IOhsDataWrite changes the host's records, each change
  one edit, by the rules the host has for them. IOhsSeries puts amounts by period under
  the bars of a chart, such as costs by month. IOhsTimers ticks a plugin on the thread of the
  user interface, so work the plugin does on threads of its own can report how far it got.

  Feature level

  Additions that do not break a plugin built before them keep OHS_PLUGIN_API_VERSION as it
  is. Each set of them raises OHS_API_LEVEL, which a host gives as GetInfo('host.apilevel');
  a host that gives none is at level 1. A plugin that needs an addition asks for it with
  Supports, or checks the level in its Initialize:

    1  this unit as first released
    2  IOhsTimers, OHS_CTRL_PROGRESS, the keys host.batch and option.<key>
    3  OHS_CTRL_DRAWING, IOhsPrint and IOhsPrintSource
    4  OHS_CTRL_CANVAS with IOhsCanvas and its events, OHS_CTRL_COLOUR, OHS_CTRL_TREE,
       OHS_CTRL_PROPERTIES, IOhsScenePages, IOhsPagePictures, IOhsClipboard, IOhsBatchReport
       with OHS_EVENT_BATCH, the keys selection.*
    5  OHS_CTRL_RIBBON, OHS_CTRL_SPLIT and IOhsControlLook: a window of a plugin with a ribbon
       of its own, buttons with glyphs, and two parts side by side with a bar between them

  Drawings

  OHS_CTRL_DRAWING shows a display list: a text of one primitive a line, its fields apart
  by #9, numbers with a point for decimals, lengths in millimetres from the top left. The
  first line gives the size the drawing was made for; the host scales it to fit. Colours
  are roles the host gives from its theme (OHS_ROLE_*), or #RRGGBB. ohs.plugin.drawing
  builds and reads such lists (TOhsDrawingBuilder, OhsParseDrawing).

    size  <width> <height>
    rect  <id> <x> <y> <width> <height> <fill> <stroke>        (fill or stroke '' for none)
    line  <id> <x1> <y1> <x2> <y2> <colour> <width>
    poly  <id> <colour> <width> <x1> <y1> <x2> <y2> ...         (the points apart by spaces)
    text  <id> <x> <y> <size in points> <colour> <l|c|r> <0|1 bold> <text>
                                                              (x the left, centre or right; y the top)

  A click on the drawing gives OHS_EVT_CLICK; GetText then gives the id of the primitive
  under the mouse, the last drawn first ('' for none). IOhsPrint prints pages of display
  lists through the host's own print preview and PDF, in its title block. }
(* Canvases (level 4)

  OHS_CTRL_CANVAS shows a scene the user works in: items, each with an id and the shapes
  it is drawn with, in drawing units (millimetres) with y going up. The host draws, zooms,
  pans, finds the item under the mouse and marks the selected ones; what a drag does is the
  plugin's to say. It hears of the mouse and the keys with the id of the item, and sends the
  items that changed. AddControl gives nil on a host without a canvas.

  The control also supports IOhsCanvas:

    lControl:=lPanel.AddControl(OHS_CTRL_CANVAS,'plate','');
    if Supports(lControl, IOhsCanvas, lCanvas) then ...

  A scene is JSON, whole ("whole": true, everything before it goes) or the changes to the one
  shown. All members but "items" may be left out, and then stay as they were:

    { "whole": true,
      "layers": [ {"id": "grid", "locked": true}, {"id": "content"} ],
      "styles": { "bar": {"pen": {"color": "#FF1F3864", "width": 1, "weightMM": 0.18},
                          "brush": {"color": "#FF8FB4E3", "style": "solid"}} },
      "page": [0, -297, 420, 297], "rulers": true, "pan": true,
      "items": [ {"id": "e1", "layer": "content", "z": 5, "grips": "lr",
                  "shapes": [ {"style": "bar", "type": "TPolygon2D", "points": [[0, 0], ...]} ]} ],
      "links": [ {"box": [20, -40, 80, -32], "url": "https://example.com"} ],
      "remove": [ "e7" ] }

    layers  from the back to the front, 255 at most. The user cannot pick items of a "locked"
            one, and sees nothing of a "hidden" one
    styles  pens and brushes by name, as many as needed, in the form OHSCADSys gives its layers
            in JSON: the pen's colour is also the colour of text. "opaque": false is no
            background behind text
    page    left, bottom, width and height of the paper, drawn as an outline; null for none
    pan     true: dragging where there is no item moves the view. Otherwise those mouse events go
            to the plugin too, with no item; the middle button always moves the view. With "pan" a
            click on nothing that does not move is still told, as down and up
    items   "z" orders the items of a layer, lowest at the back; "grips" are the sides and
            corners of a selected item that can be dragged: l, r, t, b, lt, rt, lb, rb, apart by
            spaces. An item sent again is replaced as a whole; what it had for layer, z and
            grips stays when the new one does not say. "clip" is the left, bottom, right and top
            its shapes are cut off at
    links   boxes (left, bottom, right, top) that lead somewhere on a page of IOhsScenePages. A PDF
            has them; a canvas pays them no heed
    shapes  the standard 2D shapes of OHSCADSys in its JSON (CS4JSON), with the name of a style

  ohs.plugin.scene writes scenes and overlays and reads events. After an event GetText of the
  control (and IOhsCanvas.GetEvent) tells what it was, its fields apart by #9:

    <what> <item> <grip> <x> <y> <button> <keys> <value>

    what    down, move, up, hover (OHS_EVT_MOUSE), key, wheel, dblclick, context, menu
    button  left, middle or right
    keys    of shift, ctrl, alt and meta those that are down, apart by spaces
    value   the key ('Delete', 'ArrowLeft', 'a'), the notches of the wheel, or the id of the
            item picked in the menu

  Moves are told while a button is down, and as hover when the mouse comes over another item or
  grip. While a button is down, items that change are drawn over the picture, so a drag stays
  quick however large the scene is. *)
unit ohs.plugin.api;

{$IFDEF FPC}
  {$MODE Delphi}{$H+}
  {$INTERFACES COM}
{$ENDIF}

interface

const
  // Raise when a change breaks plugins built for the previous version.
  OHS_PLUGIN_API_VERSION = 1;

  // Goes up with each set of additions that does not break a plugin (see Feature level).
  OHS_API_LEVEL = 5;

  // The name a plugin library exports its entry point under.
  OHS_PLUGIN_ENTRY = 'OhsPluginEntry';

  // A plugin library sold on its own may also export a TOhsPluginProduct under this name: the number of
  // the product its licence is for. The host checks that licence before it calls the entry point
  // (TOhsPluginManager.OnLicense), and the plugin checks it again itself.
  OHS_PLUGIN_PRODUCT = 'OhsPluginProduct';

  // Results of the entry point.
  OHS_OK               = 0;
  OHS_E_API_VERSION    = 1; // the plugin does not support the host's API version
  OHS_E_FAILED         = 2;

  // Keys of IOhsPlugin.GetInfo
  OHS_INFO_ID          = 'id';          // unique, for example 'com.owlhat.hello'
  OHS_INFO_NAME        = 'name';
  OHS_INFO_VERSION     = 'version';
  OHS_INFO_AUTHOR      = 'author';
  OHS_INFO_DESCRIPTION = 'description';
  OHS_INFO_ERROR       = 'error';       // why Initialize returned False, when it says

  // Keys of IOhsHost.GetInfo
  OHS_HOST_NAME        = 'host.name';
  OHS_HOST_VERSION     = 'host.version';
  OHS_HOST_UI          = 'host.ui';     // 'fresnel' for the Fresnel adapters
  OHS_HOST_PLUGINDIR   = 'host.plugindir';
  OHS_HOST_APILEVEL    = 'host.apilevel'; // OHS_API_LEVEL of the host; none is level 1
  // 'true' when the host runs without a user to answer, such as from a command line: a
  // plugin asks no questions and opens no windows then (level 2)
  OHS_HOST_BATCH       = 'host.batch';
  // The prefix of options the user gave the host for plugins, such as on its command
  // line: GetInfo('option.iterations') (level 2). '' for an option not given.
  OHS_HOST_OPTION      = 'option.';

  // IOhsCommand.GetKind
  OHS_CMD_BUTTON       = 0; // runs Execute
  OHS_CMD_TOGGLE       = 1; // flips its checked state; the plugin reports it in GetState
  OHS_CMD_SEPARATOR    = 2; // a divider in a menu or toolbar; nothing to execute

  // IOhsCommand.GetState, a set of flags; 0 is a normal, enabled, visible command
  OHS_STATE_DISABLED   = 1;
  OHS_STATE_CHECKED    = 2;
  OHS_STATE_HIDDEN     = 4;

  // Size hint for AddCommand; the host may choose another one when space runs out
  OHS_SIZE_DEFAULT     = 0;
  OHS_SIZE_LARGE       = 1; // large ribbon button with the glyph above the caption
  OHS_SIZE_MEDIUM      = 2; // small glyph and caption
  OHS_SIZE_SMALL       = 3; // glyph only

  // Glyph formats of IOhsCommand.GetGlyph
  OHS_GLYPH_NONE       = 0;
  OHS_GLYPH_PNG        = 1; // PNG bytes; 32x32 for large buttons, the host scales

  // Kinds of IOhsPanel.AddControl
  OHS_CTRL_LABEL       = 0;
  OHS_CTRL_BUTTON      = 1;
  OHS_CTRL_EDIT        = 2;
  OHS_CTRL_MEMO        = 3;
  OHS_CTRL_CHECKBOX    = 4;
  OHS_CTRL_COMBOBOX    = 5; // SetItems with lines separated by #10
  OHS_CTRL_GROUP       = 6; // a captioned box; use AsPanel to add controls to it
  OHS_CTRL_ROW         = 7; // a horizontal row; use AsPanel to add controls to it
  OHS_CTRL_LIST        = 8; // a list to pick from: SetItems with lines separated by #10
  // A read-only table: SetItems with rows separated by #10 and cells by #9, the first
  // row the column titles; a title that starts with '>' aligns its column to the right.
  // A click picks a row: GetItemIndex (from 0, the titles not counted), GetText its cells.
  OHS_CTRL_TABLE       = 9;
  // Bars by period: SetItems with a line per period, its bars' heights as shares from 0
  // to 1 apart by #9 (a point for decimals). The first bar of a period is drawn strong,
  // the others lighter. Shares above 1 are drawn as 1.
  OHS_CTRL_CHART       = 10;
  // How far work got (level 2): SetText with a share from 0 to 1, a point for decimals,
  // such as '0.42', and after a #9 the text over the bar ('0.42'#9'420 of 1000'); the
  // caption of AddControl is that text at first. GetText gives the share back.
  OHS_CTRL_PROGRESS    = 11;
  // A drawing (level 3): SetItems with a display list (see Drawings above). A click gives
  // OHS_EVT_CLICK, and GetText the id of the primitive under the mouse.
  OHS_CTRL_DRAWING     = 12;
  // A scene to work in (level 4, see Canvases above): SetItems with a scene, GetText after an
  // event what it was; the rest through IOhsCanvas. nil on a host without one.
  OHS_CTRL_CANVAS      = 13;
  // A colour (level 4): GetText and SetText as #RRGGBB, '' for none. OHS_EVT_CHANGE.
  OHS_CTRL_COLOUR      = 14;
  // A tree to pick from (level 4): SetItems with a line per node, from the top down, its level
  // (from 0), id and text apart by #9. GetText and SetText are the id of the node picked,
  // GetItemIndex and SetItemIndex its line. OHS_EVT_CHANGE.
  OHS_CTRL_TREE        = 15;
  // A list of properties to edit (level 4): SetItems with a line per property, fields apart by
  // #9 (ohs.plugin.properties writes and reads them):
  //   group  <caption>
  //   text | number | check | colour | label  <id> <caption> <value>
  //   list  <id> <caption> <value> <choices apart by |>
  // Numbers have a point for decimals, a check is true or false. OHS_EVT_CHANGE, after which
  // GetText gives '<id>#9<value>' of the property changed; SetText with that sets one. Texts and
  // numbers are told when the user leaves the field or presses Enter. A number that is none is
  // shown as wrong and not told.
  OHS_CTRL_PROPERTIES  = 16;
  // A ribbon (level 5). AsPanel takes OHS_CTRL_GROUP only, with the caption '<tab>/<group>': a
  // group on that tab, the tab made when there is none of that caption. A group's panel takes
  // OHS_CTRL_BUTTON (a ribbon button, OHS_EVT_CLICK), OHS_CTRL_CHECKBOX (a toggle button,
  // GetChecked and SetChecked, OHS_EVT_CHANGE), OHS_CTRL_COMBOBOX, OHS_CTRL_EDIT and
  // OHS_CTRL_LABEL. IOhsControlLook gives a button its glyph and size. A host without a ribbon
  // for panels makes a row of captioned groups with ordinary buttons and check boxes.
  OHS_CTRL_RIBBON      = 17;
  // Two parts side by side with a bar between them that the user drags (level 5). AsPanel takes
  // the controls: the first is the part at the left, which takes the room that is left, the
  // others go into the part at the right. GetChecked and SetChecked: the part at the right is
  // shown, with the bar; SetText its width in pixels, such as '300'. It takes the height there
  // is, as a canvas does.
  OHS_CTRL_SPLIT       = 18;

  // IOhsCanvas.Zoom
  OHS_ZOOM_ALL         = 0; // everything there is
  OHS_ZOOM_PAGE        = 1; // the page of the scene, or everything without one
  OHS_ZOOM_SELECTION   = 2; // the selected items
  OHS_ZOOM_IN          = 3;
  OHS_ZOOM_OUT         = 4;

  // Colours of a drawing by role, which the host gives from its theme (level 3)
  OHS_ROLE_TEXT        = 'text';
  OHS_ROLE_GRID        = 'grid';
  OHS_ROLE_AXIS        = 'axis';
  OHS_ROLE_BAR         = 'bar';
  OHS_ROLE_BAR_LIGHT   = 'barLight';
  OHS_ROLE_LINE        = 'line';
  OHS_ROLE_CRITICAL    = 'critical';
  OHS_ROLE_MARKER      = 'marker';
  OHS_ROLE_BACK        = 'back';

  // IOhsControlEvents.Event
  OHS_EVT_CLICK        = 1;
  OHS_EVT_CHANGE       = 2;
  // The window of a panel was closed by the user (window: locations); aControl is nil
  OHS_EVT_CLOSE        = 3;
  // Events of a canvas (level 4); GetText of the control tells the rest
  OHS_EVT_MOUSE        = 4; // a button down or up, a move while one is down, another item hovered
  OHS_EVT_KEY          = 5; // a key down while the canvas has the focus
  OHS_EVT_WHEEL        = 6; // the wheel was turned; the canvas has zoomed already
  OHS_EVT_DBLCLICK     = 7;
  OHS_EVT_CONTEXT      = 8; // the right button: IOhsCanvas.ShowMenu during the event shows a menu
  OHS_EVT_MENU         = 9; // an item of that menu was picked

  // IOhsHost.ShowMessage
  OHS_MSG_INFO         = 0;
  OHS_MSG_WARNING      = 1;
  OHS_MSG_ERROR        = 2;

  // IOhsHost.Log: a line that starts with OHS_LOG_EXCEPTION reports an exception the plugin
  // caught itself (the helpers do so, OhsReportException): 'Exception: <class>: <message>',
  // then 'Where: <what the host called>' and the plugin's call stack, one frame a line. A
  // host may make an error report of it; any other line is an ordinary note.
  OHS_LOG_EXCEPTION    = 'Exception: ';
  OHS_LOG_WHERE        = 'Where: ';

  // Events a host publishes through IOhsHost.Subscribe. Hosts may add their own.
  OHS_EVENT_SELECTION  = 'selection';  // context: source, and what was selected
  OHS_EVENT_CLOSING    = 'closing';    // the host is about to close
  // Events of a host with a document, such as a project. Context: data.version.
  OHS_EVENT_PROJECT_OPENED    = 'project.opened';    // another document: new, opened
  OHS_EVENT_PROJECT_CHANGED   = 'project.changed';   // its data changed (also by undo)
  OHS_EVENT_PROJECT_SCHEDULED = 'project.scheduled'; // it was scheduled again
  // In a batch run (level 4), when the host has done its own work and before it saves: a plugin does
  // what its options ask for, and says with IOhsBatchReport what went wrong
  OHS_EVENT_BATCH = 'batch.run';

  // Common context keys
  OHS_CTX_LOCATION     = 'location';   // where the command was run from
  OHS_CTX_SOURCE       = 'source';     // the id of the control the event came from
  OHS_CTX_ROW          = 'row';        // a grid row index
  OHS_CTX_ACTIVITY_CODE = 'activity.code';
  OHS_CTX_ACTIVITY_NAME = 'activity.name';
  // Every selected activity (level 4): how many, and their codes and unique ids apart by #10.
  // The ids only of a host whose activities have them.
  OHS_CTX_SELECTION_COUNT = 'selection.count';
  OHS_CTX_SELECTION_CODES = 'selection.codes';
  OHS_CTX_SELECTION_UIDS  = 'selection.uids';
  OHS_CTX_DATA_VERSION = 'data.version'; // IOhsDataAccess.GetDataVersion at the event

  // Kinds of values: of the fields of a record set, and of a field a plugin adds.
  // A number is a Double. A date is a Double too: days since 30 December 1899 (a
  // TDateTime), 0 for none; its text is yyyy-mm-dd. A boolean is 0 or 1, its text
  // 'true' or 'false'. Number texts have a point for decimals and no thousands.
  OHS_VALUE_TEXT       = 0;
  OHS_VALUE_NUMBER     = 1;
  OHS_VALUE_DATE       = 2;
  OHS_VALUE_BOOLEAN    = 3;

  // Options of a key of IOhsStore (IOhsDataWrite.SetKeyOptions), a set of flags
  OHS_KEY_PROGRESS     = 1; // progress: not kept when the document is the template of a new one

  // Formats of IOhsClipboard (level 4)
  OHS_CLIP_TEXT        = 'text/plain';     // UTF-8
  OHS_CLIP_SVG         = 'image/svg+xml';  // UTF-8
  OHS_CLIP_PNG         = 'image/png';      // a Windows host adds a bitmap for older programs
  OHS_CLIP_EMF         = 'image/emf';      // Windows only
  OHS_CLIP_PDF         = 'application/pdf';

  // The periods of a series (IOhsSeriesProvider.GetSeries), as the chart is zoomed
  OHS_PERIOD_DAY       = 0;
  OHS_PERIOD_WEEK      = 1;
  OHS_PERIOD_MONTH     = 2;

type
  POhsChar = PAnsiChar; // always UTF-8

  { A read only set of values, handed to commands, events and cell providers. }
  IOhsContext = interface
    ['{4E0B3E1A-6F0C-4C1B-9E44-2B7F2C3B8A01}']
    function GetCount: Integer; stdcall;
    function GetKey(aIndex: Integer): POhsChar; stdcall;
    // '' when the key is not there
    function GetValue(aKey: POhsChar): POhsChar; stdcall;
  end;

  { Something a user can run: a ribbon or toolbar button, or a menu item.
    The plugin implements it. The host asks for caption, glyph and state when it
    builds the control, and again after the plugin calls IOhsUI.CommandChanged. }
  IOhsCommand = interface
    ['{7C3D0F52-1B6A-4E9B-8A63-0E5D7F1C2B02}']
    function GetId: POhsChar; stdcall;
    function GetCaption: POhsChar; stdcall;
    function GetHint: POhsChar; stdcall;
    function GetKind: Integer; stdcall;          // OHS_CMD_*
    function GetState: Integer; stdcall;         // OHS_STATE_*
    // aData is owned by the command and valid while it lives
    function GetGlyph(out aData: Pointer; out aSize: Integer): Integer; stdcall; // OHS_GLYPH_*
    procedure Execute(const aContext: IOhsContext); stdcall;
  end;

  IOhsPanel = interface;

  { A control a host built for a plugin's panel. }
  IOhsControl = interface
    ['{2A9E6B13-5D4C-47F0-B1E8-6C3A9D0F4B03}']
    function GetId: POhsChar; stdcall;
    function GetKind: Integer; stdcall;
    function GetText: POhsChar; stdcall;
    procedure SetText(aText: POhsChar); stdcall;
    function GetChecked: LongBool; stdcall;
    procedure SetChecked(aValue: LongBool); stdcall;
    function GetItemIndex: Integer; stdcall;
    procedure SetItemIndex(aValue: Integer); stdcall;
    // Lines separated by #10
    procedure SetItems(aItems: POhsChar); stdcall;
    procedure SetEnabled(aValue: LongBool); stdcall;
    procedure SetVisible(aValue: LongBool); stdcall;
    procedure SetHint(aText: POhsChar); stdcall;
    // nil unless the control is a group or a row
    function AsPanel: IOhsPanel; stdcall;
  end;

  { Implemented by a plugin to hear about its panel controls. }
  IOhsControlEvents = interface
    ['{9F1C2D84-3E7B-4A65-8D29-1B4E7C6A0D04}']
    procedure ControlEvent(const aControl: IOhsControl; aEvent: Integer); stdcall; // OHS_EVT_*
  end;

  { A panel of controls the host built in one of its areas. }
  IOhsPanel = interface
    ['{5B8D4E26-0C9A-4F31-A7D6-3E2B1F8C5A05}']
    function AddControl(aKind: Integer; aId, aCaption: POhsChar): IOhsControl; stdcall;
    // nil when there is no control with that id in this panel or its groups
    function FindControl(aId: POhsChar): IOhsControl; stdcall;
    // One handler for all controls of the panel and its groups; nil to stop
    procedure SetEvents(const aEvents: IOhsControlEvents); stdcall;
    procedure SetCaption(aCaption: POhsChar); stdcall;
    procedure Clear; stdcall;
  end;

  { Implemented by a plugin to fill a column it added to a grid or Gantt table.
    aRow carries what the host knows of the row, such as OHS_CTX_ROW or the
    activity keys. }
  IOhsCellProvider = interface
    ['{C6E2A0B7-8D15-4F9C-9B3A-4D7E0F2C6B06}']
    function GetCellText(const aRow: IOhsContext; aField: POhsChar): POhsChar; stdcall;
  end;

  { Implemented by a plugin to hear about host events. }
  IOhsEventSink = interface
    ['{E1D7B3C8-2F46-4A0E-8C51-7A9F3B2D4E07}']
    procedure HandleEvent(aEvent: POhsChar; const aContext: IOhsContext); stdcall;
  end;

  { What a plugin may add to the user interface. Everything a plugin adds is
    removed again when the plugin is unloaded.
    Commands and columns for a location nobody shows yet are kept, and appear when
    the host adds that location later (a contextual tab, a second grid). A panel
    needs its location to exist now: AddPanel returns 0 and no panel otherwise.
    Handles are never 0; 0 means the call failed. }
  IOhsUI = interface
    ['{0D4F8A39-6B21-4C7E-9E15-8F3A2C7B1D08}']
    function HasLocation(aLocation: POhsChar): LongBool; stdcall;
    // aOrder sorts the contributions of all plugins in one place, lowest first
    function AddCommand(aLocation: POhsChar; const aCommand: IOhsCommand;
      aSize, aOrder: Integer): Integer; stdcall;
    // A panel in a panel location. The panel lives until the plugin removes it.
    function AddPanel(aLocation, aCaption: POhsChar; out aPanel: IOhsPanel): Integer; stdcall;
    // A column in a grid or gantt location. aField is passed back to the provider.
    function AddColumn(aLocation, aTitle, aField: POhsChar; aWidth: Integer;
      const aProvider: IOhsCellProvider): Integer; stdcall;
    procedure Remove(aHandle: Integer); stdcall;
    // Call after the caption, glyph or state of a command changed
    procedure CommandChanged(const aCommand: IOhsCommand); stdcall;
    // Call after the cell texts of a column changed
    procedure ColumnChanged(aHandle: Integer); stdcall;
  end;

  { The host as one plugin sees it. Each plugin gets its own, so the host knows
    whose contributions to remove. }
  IOhsHost = interface
    ['{8A2C5E41-9D37-4B6F-A0C8-5E1D3B7F2A09}']
    function GetApiVersion: Integer; stdcall;
    function GetInfo(aKey: POhsChar): POhsChar; stdcall;
    function UI: IOhsUI; stdcall;
    procedure ShowMessage(aKind: Integer; aText: POhsChar); stdcall;
    procedure Log(aText: POhsChar); stdcall;
    // The context the user is in now, such as the selected activity
    function GetContext: IOhsContext; stdcall;
    function Subscribe(aEvent: POhsChar; const aSink: IOhsEventSink): Integer; stdcall;
    procedure Unsubscribe(aHandle: Integer); stdcall;
  end;

  { A record set the host lent: a table of records, each a value per field, copied
    when it was opened. Records and fields count from 0. Text and number of a value
    out of range are '' and 0. }
  IOhsRecords = interface
    ['{B0D05B5E-5602-49AC-B196-CA2BC39CB2F1}']
    function GetName: POhsChar; stdcall;
    function GetRecordCount: Integer; stdcall;
    function GetFieldCount: Integer; stdcall;
    function GetFieldName(aField: Integer): POhsChar; stdcall;
    function GetFieldKind(aField: Integer): Integer; stdcall;   // OHS_VALUE_*
    // -1 when there is no such field
    function FieldIndex(aName: POhsChar): Integer; stdcall;
    function GetText(aRecord, aField: Integer): POhsChar; stdcall;
    function GetNumber(aRecord, aField: Integer): Double; stdcall;
    // Where the record is in the whole record set, unfiltered: the record number
    // the host passes to a field provider. -1 for a record set without numbers.
    function GetRecordNumber(aRecord: Integer): Integer; stdcall;
  end;

  { The host's data, read only. Supported by the IOhsHost of a host that lends it. }
  IOhsDataAccess = interface
    ['{8887DF07-7AE5-4C8C-A56C-13017B1C1248}']
    // The names of the record sets there are, separated by #10
    function GetRecordSets: POhsChar; stdcall;
    // A copy of a record set; nil when there is none of that name. Each value of
    // aFilter whose key is a field keeps only the records with that text (ignoring
    // case); other keys are parameters the record set may take. aFilter may be nil.
    function OpenRecords(aName: POhsChar; const aFilter: IOhsContext): IOhsRecords; stdcall;
    // Goes up each time the data changes, so a plugin knows when what it opened or
    // worked out before is out of date.
    function GetDataVersion: Integer; stdcall;
  end;

  { Implemented by a plugin for the fields it adds. aRecord is the record number
    in the record set the field belongs to (IOhsRecords.GetRecordNumber). }
  IOhsFieldProvider = interface
    ['{946B0FB4-2441-44AE-8B2F-E0F30DB2CB8D}']
    // aDecimals: for a number, -1 for as it comes
    function GetFieldText(aField: POhsChar; aRecord, aDecimals: Integer): POhsChar; stdcall;
    // False when the record has no value
    function GetFieldNumber(aField: POhsChar; aRecord: Integer; out aValue: Double): LongBool; stdcall;
    // A total of the field, such as a report's, as text; '' to let the host write it
    function GetTotalText(aField: POhsChar; aValue: Double): POhsChar; stdcall;
  end;

  { Fields a plugin adds to the records of the host. Supported by the IOhsHost of a
    host that takes them. Handles are never 0; 0 means the call failed, such as for
    a key the host or another plugin already has. A field goes with its plugin. }
  IOhsFields = interface
    ['{F21C0F14-F1FC-4EE8-B064-8AF9A2D05058}']
    function AddField(aRecordSet, aKey, aTitle: POhsChar; aKind, aWidth: Integer;
      const aProvider: IOhsFieldProvider): Integer; stdcall;
    procedure RemoveField(aHandle: Integer); stdcall;
    // Call after the values of the plugin's fields changed
    procedure FieldsChanged; stdcall;
  end;

  { Values a plugin keeps in the host's document, as JSON text by key. Supported by
    the IOhsHost of a host that has a document. Use keys of your own; the host refuses
    keys it keeps itself. }
  IOhsStore = interface
    ['{2058E783-3294-44C8-A5C1-142E10BBEB1F}']
    // The value of aKey as JSON text; '' when there is none
    function GetValue(aKey: POhsChar): POhsChar; stdcall;
    // Sets aKey to the JSON text aJson, '' to remove it, as one edit the user can undo.
    // False when the host refuses: not JSON, or a key of the host.
    function SetValue(aKey, aJson: POhsChar): LongBool; stdcall;
  end;

  { Changes to the host's records, by the rules the host has for them, each one edit
    the user can undo. Supported by the IOhsHost of a host that takes them. }
  IOhsDataWrite = interface
    ['{C9E96733-0E33-4C07-B161-EA3A31C3BC69}']
    // Changes records of aRecordSet as described by the JSON text aChange, in the form
    // the host documents for that record set. '' when done, otherwise why not; then
    // nothing changed.
    function WriteRecords(aRecordSet, aChange: POhsChar): POhsChar; stdcall;
    // OHS_KEY_* options of a key of IOhsStore; False when the host refuses
    function SetKeyOptions(aKey: POhsChar; aOptions: Integer): LongBool; stdcall;
  end;

  { Implemented by a plugin: the amounts of a series. }
  IOhsSeriesProvider = interface
    ['{5B8E2F7A-3C14-4D69-9A0B-7E2C6F1D4A83}']
    // The amounts by period of aPeriod (OHS_PERIOD_*) that the chart shows from
    // aFirstDay to aLastDay (yyyy-mm-dd). Lines separated by #10: first a subtitle
    // (may be empty), then one per period, its values separated by #9:
    //   start, end (yyyy-mm-dd, the end not included), amount, running total[, text]
    // Amounts with a point for decimals; the text is written over the period's bar.
    function GetSeries(aPeriod: Integer; aFirstDay, aLastDay: POhsChar): POhsChar; stdcall;
  end;

  { Series under the bars of a chart, at a location such as 'gantt:main'. The chart
    has room for one at a time: the one shown last. IOhsUI.Remove takes one away. }
  IOhsSeries = interface
    ['{D2A47C19-6E83-4F0B-B5D1-9C3E8A2F7B64}']
    // 0 when there is no chart at aLocation that shows series
    function AddSeries(aLocation, aTitle: POhsChar; const aProvider: IOhsSeriesProvider): Integer; stdcall;
    // Shows it in the chart, or takes it away (the host's own series shows again)
    procedure ShowSeries(aHandle: Integer; aShow: LongBool); stdcall;
    // Call after its amounts changed, such as on project.changed
    procedure SeriesChanged(aHandle: Integer); stdcall;
  end;

  { Implemented by a plugin: what to do at each tick of a timer. }
  IOhsTimerSink = interface
    ['{6C1E9A47-3B58-4D2F-8E06-A4B7C2D9F311}']
    procedure Tick(aHandle: Integer); stdcall;
  end;

  { Timers of the host (level 2). The host calls Tick on the thread of its user interface,
    every aIntervalMs milliseconds or a little later, until the timer is stopped; a plugin's
    timers stop when it is unloaded. Supported by the IOhsHost of a host that has them. }
  IOhsTimers = interface
    ['{A93F5D20-7E41-4B8C-9D13-5F2E6B0C8A72}']
    // A handle, never 0; 0 when the host cannot start one
    function StartTimer(aIntervalMs: Integer; const aSink: IOhsTimerSink): Integer; stdcall;
    procedure StopTimer(aHandle: Integer); stdcall;
  end;

  { Pages to print, made by a plugin (level 3): a display list of each page's body. The host
    asks again for another paper, so the pages may differ by size. }
  IOhsPrintSource = interface
    ['{2D7B4E19-8C35-4A60-B1F2-93E6C0A5D847}']
    // The number of pages for a body aWidthMm by aHeightMm
    function PageCount(aWidthMm, aHeightMm: Double): Integer; stdcall;
    // Page aIndex (from 0) of those: a display list, with a size line of the body's size
    function Page(aIndex: Integer; aWidthMm, aHeightMm: Double): POhsChar; stdcall;
  end;

  { A print source may support this as well (level 4): then its pages are scenes (see Canvases)
    instead of display lists, each on paper of its own size and with nothing of the host around
    it: no title block, no margins and no footer. PageCount is asked with 0 by 0, and Page with
    the size given here. The "page" of the scene is the paper, or 0, 0 to the size without one. }
  IOhsScenePages = interface
    ['{83D50A6E-1F47-4C29-B8E3-5A9D7C20F164}']
    // False when there is no such page
    function PageSize(aIndex: Integer; out aWidthMm, aHeightMm: Double): LongBool; stdcall;
  end;

  { Printing through the host (level 3): its print preview, with its paper, page setup and
    title block, and its PDF. Supported by the IOhsHost of a host that prints. }
  IOhsPrint = interface
    ['{F4A1C6D3-0B72-4E95-8A3D-6C27B9E140F5}']
    // Opens the print preview of aSource's pages, under aTitle
    procedure Preview(aTitle: POhsChar; const aSource: IOhsPrintSource); stdcall;
    // Writes aSource's pages as PDF to aFileName on the host's paper: '' when written,
    // otherwise why not
    function ExportPdf(aTitle: POhsChar; const aSource: IOhsPrintSource; aFileName: POhsChar): POhsChar; stdcall;
  end;

  { Pages that are scenes (IOhsScenePages) as pictures (level 4), drawn by the host as it prints
    them. Supported by the IOhsHost of a host that can. }
  IOhsPagePictures = interface
    ['{B41D7A93-5E28-4C06-8F7B-D2A9361E0C54}']
    // Writes page aPage (from 0) of aSource to aFileName, as OHS_CLIP_PNG of aDpi dots to the
    // inch, its paper white or left out with aTransparent, or as OHS_CLIP_SVG: '' when written,
    // otherwise why not
    function ExportPicture(const aSource: IOhsPrintSource; aPage: Integer; aFormat: POhsChar; aDpi: Integer;
      aTransparent: LongBool; aFileName: POhsChar): POhsChar; stdcall;
    // Puts page aPage on the clipboard in the formats that other programs paste best: '' when
    // done, otherwise why not
    function CopyPage(const aSource: IOhsPrintSource; aPage: Integer): POhsChar; stdcall;
  end;

  { What goes wrong in a batch run (level 4): the host puts it in its report, and ends with an exit
    code that says so. Supported by the IOhsHost of a host with batch runs. }
  IOhsBatchReport = interface
    ['{E7C05B26-91D4-4F3A-A6B8-3D1F7A52C90E}']
    // What went wrong, where, why, and how to put it right; '' for what there is nothing to say about
    procedure Problem(aWhat, aWhere, aWhy, aFix: POhsChar); stdcall;
  end;

  { Preferences of a plugin: values it keeps for the user apart from any document,
    such as a choice made the last time. The host keeps them for each plugin.
    Supported by the IOhsHost of a host that keeps preferences. }
  IOhsPreferences = interface
    ['{7E3B9A51-2C64-4F08-9D1E-6A5C0B8F3D27}']
    // The value of aKey as JSON text; '' when there is none
    function GetPreference(aKey: POhsChar): POhsChar; stdcall;
    // Sets aKey to the JSON text aJson, '' to remove it. False when the host refuses,
    // such as for text that is not JSON.
    function SetPreference(aKey, aJson: POhsChar): LongBool; stdcall;
  end;

  { What a plugin puts on the clipboard: the same thing in one or more formats, best first. }
  IOhsClipboardData = interface
    ['{C07E4B92-6D13-4F58-A9C4-28F1B6E3D075}']
    function GetFormatCount: Integer; stdcall;
    function GetFormat(aIndex: Integer): POhsChar; stdcall; // OHS_CLIP_*
    // The bytes of a format, owned by the object
    function GetData(aIndex: Integer; out aData: Pointer; out aSize: Integer): LongBool; stdcall;
  end;

  { The clipboard (level 4). Supported by the IOhsHost of every host at that level. }
  IOhsClipboard = interface
    ['{19B6F3D8-72AE-4D05-8C61-E45A0D9B2F73}']
    // Replaces what is on the clipboard by aData: '' when done, otherwise why not. Formats the
    // host or its system does not know are left out; with none left nothing changes.
    function PutClipboard(const aData: IOhsClipboardData): POhsChar; stdcall;
  end;

  { A canvas (level 4), supported by a control of OHS_CTRL_CANVAS. Ids are those of the items of
    the scene; positions are in drawing units, y going up. }
  IOhsCanvas = interface
    ['{5E2F8C41-A6D7-4B30-9F18-7C3D0E6B5A29}']
    // A scene or changes to it, as SetItems: '' when shown, otherwise what is wrong with it,
    // and then nothing changed
    function SetScene(aScene: POhsChar): POhsChar; stdcall;
    // The items drawn as selected, apart by #10; '' for none. Ids that are not there are left out.
    procedure Select(aIds: POhsChar); stdcall;
    function GetSelected: POhsChar; stdcall;
    // Moves the view when the item is not wholly in it
    procedure ScrollTo(aId: POhsChar); stdcall;
    procedure Zoom(aWhat: Integer); stdcall; // OHS_ZOOM_*
    procedure GetView(out aLeft, aBottom, aWidth, aHeight: Double); stdcall;
    // At least this much in view
    procedure SetView(aLeft, aBottom, aWidth, aHeight: Double); stdcall;
    // A CSS name, such as 'crosshair'; '' for the canvas's own
    procedure SetCursor(aName: POhsChar); stdcall;
    // Marks over the scene, which stay until the next call; '' for none. A line each, fields
    // apart by #9 (ohs.plugin.scene writes them):
    //   guide <h|v> <y or x>              a line across the view
    //   snap <x> <y>                      a mark at a point
    //   band <x1> <y1> <x2> <y2>          a rubber band
    //   text <x> <y> <text>               such as the date under the mouse
    procedure SetOverlay(aOverlay: POhsChar); stdcall;
    // During OHS_EVT_CONTEXT: a menu at the mouse, a line per item, its id and caption apart by
    // #9, and after another #9 'checked', 'disabled' or both apart by a space; '-' is a divider
    procedure ShowMenu(aItems: POhsChar); stdcall;
    // What the last event was, as GetText
    function GetEvent: POhsChar; stdcall;
  end;

  { The look of a button (level 5), supported by the controls of a host that has it: such as a
    button on a ribbon of a panel (OHS_CTRL_RIBBON). Ask for it with Supports. The panel of a
    window ('window:...') has it too: its glyph is the icon at the top left of the window. }
  IOhsControlLook = interface
    ['{8B4D2E6A-1C73-4F95-A0B8-3E9D5C7F1A42}']
    // aData as IOhsCommand.GetGlyph (OHS_GLYPH_*), copied by the host; aSize 0 takes it away
    procedure SetGlyph(aData: Pointer; aSize, aFormat: Integer); stdcall;
    // OHS_SIZE_*: a large button with the glyph above its caption, a medium or a small one
    procedure SetSize(aSize: Integer); stdcall;
  end;

  { The host's dialogs for a plugin. Supported by the IOhsHost of a host that has them. }
  IOhsDialogs = interface
    ['{3F6D0C82-9B17-4A5E-8E43-1D7A2B5C9F60}']
    // Asks the user for a file to save to (aSave) or to open. aFilter as
    // 'CSV (*.csv)|*.csv'; aFileName is the name proposed. The file name picked, or ''
    // when the user cancelled. The plugin reads or writes the file itself.
    function FileDialog(aSave: LongBool; aTitle, aFilter, aFileName: POhsChar): POhsChar; stdcall;
  end;

  { The plugin. Initialize is where it adds its commands and panels; Finalize
    must drop every reference it holds to host objects. }
  IOhsPlugin = interface
    ['{B3F9D6E2-4A58-4C1D-8B7E-9C2A5F0D3E10}']
    function GetInfo(aKey: POhsChar): POhsChar; stdcall;
    function Initialize(const aHost: IOhsHost): LongBool; stdcall;
    procedure Finalize; stdcall;
  end;

  { The function each plugin library exports as OHS_PLUGIN_ENTRY. }
  TOhsPluginEntry = function(aApiVersion: Integer; out aPlugin: IOhsPlugin): Integer; stdcall;

  { The function a licensed plugin library exports as OHS_PLUGIN_PRODUCT; 0 is no licence needed. }
  TOhsPluginProduct = function: Integer; stdcall;

implementation

end.
