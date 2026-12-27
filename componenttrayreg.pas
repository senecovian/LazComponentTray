unit ComponentTrayReg;

{$mode objfpc}{$H+}

interface

procedure Register;

implementation

uses
  Classes, SysUtils, Types, Math, TypInfo, Forms, Controls, Graphics, ExtCtrls,
  Menus, MenuIntf, StdCtrls, Buttons, LCLType, LMessages, LCLIntf, ActnList,
  ComponentReg, ComponentEditors, FormEditingIntf, PropEdits, IDEImagesIntf,
  PackageIntf, BaseIDEIntf, EditBtn, ObjectInspector, IDEWindowIntf, LazConfigStorage, SrcEditorIntf, ComCtrls, TrayModel, IDECommands,
  LazIDEIntf;

const
  ConfigFile = 'lazcomponenttray.xml';
  Columns: array[0..4] of string = ('Name','Type','Category','Package','Unit');
  cmdEdit=1; cmdRename=2; cmdDelete=3; cmdCut=4; cmdCopy=5; cmdPaste=6;
  cmdAll=7; cmdIcons=8; cmdSearchLeft=9; cmdFilter=10; cmdSearchRight=11; cmdSearchWide=12; cmdLockSort=13; cmdShowSearch=14; cmdCollapse=15; cmdStartCollapsed=16;
  SearchCompact=220; SearchMin=120;
  cmdView=20; cmdGroup=30; cmdSort=50; cmdVerb=100;

type
  TOptions = record
    View, Group, Sort: Integer;
    Col: array[0..4] of Integer;
    Icons, Filter, Enabled, SearchRight, LockSort, ShowSearch, Collapsed, StartCollapsed: Boolean;
    TrayHeight: Integer;
    SearchWidth, SearchOffset: Integer;
  end;


  TTrayVisibility = class(TIDEComponentsMaster)
  public
    Previous: TIDEComponentsMaster;
    function DrawNonVisualComponents(ALookupRoot: TComponent): Boolean; override;
  end;

  TTrayGrip = class(TPanel)
  public
    property MouseCapture;
  end;

  TTraySearch = class(TCustomControlFilterEdit)
  protected
    procedure EditKeyDown(var Key: Word; Shift: TShiftState); override;
    procedure EditKeyPress(var Key: Char); override;
    procedure SortAndFilter; override;
    procedure ApplyFilterCore; override;
    procedure MoveNext(ASelect: Boolean = False); override;
    procedure MovePrev(ASelect: Boolean = False); override;
    procedure MovePageUp(ASelect: Boolean = False); override;
    procedure MovePageDown(ASelect: Boolean = False); override;
    procedure MoveHome(ASelect: Boolean = False); override;
    procedure MoveEnd(ASelect: Boolean = False); override;
    function ReturnKeyHandled: Boolean; override;
  public
    procedure StoreSelection; override;
    procedure RestoreSelection; override;
    property OnChange;
  end;

  TTrayScroll = class(TScrollBox)
  public
    property OnUTF8KeyPress;
  end;

  TTrayWindow = class(TPanel)
  private
    Host: TCustomForm;
    Splitter: TTrayGrip;
    ResizeOrigin, ResizeHeight: Integer;
    ResizingTray: Boolean;
    Surface: TPaintBox;
    Scroll: TTrayScroll;
    NameEdit: TEdit;
    EditingName: string;
    AnchorComponent: TComponent;
    EditingComponent: TComponent;
    TrayMenu: TPopupMenu;
    SearchBar: TPanel;
    Toggle: TSpeedButton;
    MenuButton, FoldButton: TSpeedButton;
    Float: TForm;
    Followed: TCustomForm;
    SearchEdit: TTraySearch;
    LeftGrip, RightGrip: TTrayGrip;
    SearchOrigin, SearchStart, SearchStartLeft: Integer;
    ResizingSearch: Boolean;
    SearchForm: Pointer;
    PressIndex, DropAt: Integer;
    PressPoint: TPoint;
    ItemDrag, CollapseOnUp, Vacant: Boolean;
    Editor: TBaseComponentEditor;
    Entries: TEntries;
    Members: array of record
      Instance: TComponent;
      ComponentName: string;
    end;
    DragCol, DragStart, DragSize, LastWidth, LastHeight, LastPPI: Integer;
    Hot, FocusIndex, RevealIndex, HeaderSize, RowSize, IconSize: Integer;
    InLayout, ItemMenu, Dirty, Selecting, ExtendSelection: Boolean;
    OriginalIcons, HasOriginalIcons: Boolean;
    DragOrigin: TPoint;
    Marquee: TRect;
    procedure SplitterDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X,Y: Integer);
    procedure SplitterMove(Sender: TObject; Shift: TShiftState; X,Y: Integer);
    procedure SplitterUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X,Y: Integer);
    procedure FitTray(Sender: TObject);
    procedure SetTrayHeight(AHeight: Integer);
    procedure LayoutSearch;
    procedure SearchChanged(Sender: TObject);
    procedure TypeToSearch(Sender: TObject; var UTF8Key: TUTF8Char);
    function SearchSpace: Integer;
    function SearchFirst: Integer;
    function NewGrip: TTrayGrip;
    procedure GripDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X,Y: Integer);
    procedure GripMove(Sender: TObject; Shift: TShiftState; X,Y: Integer);
    procedure GripUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X,Y: Integer);
    procedure GripDoubleClick(Sender: TObject);
    procedure PaneMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X,Y: Integer);
    procedure DeselectHidden;
    function CanReorder: Boolean;
    procedure DragTo(X,Y: Integer);
    procedure CancelDrag;
    procedure Drop;
    procedure DrawDropMark(C: TCanvas);
    procedure MoveMarquee(X,Y: Integer);
    procedure FinishMarquee;
    function Highlighted(Index: Integer): Boolean;
    function OnCanvas(C: TControl): Boolean;
    procedure SelectControls(Step: Integer);
    procedure LeaveTraySelection;
    procedure Navigate(Key: Word; Shift: TShiftState);
    function ItemAt(X,Y: Integer): Integer;
    procedure Reveal(Index: Integer);
    procedure BeginRename(C: TComponent);
    procedure FinishRename(Commit: Boolean);
    procedure NameExit(Sender: TObject);
    procedure SurfaceLeave(Sender: TObject);
    procedure SetHot(Index: Integer);
    procedure FocusChanged(Sender: TObject);
    procedure FormResize(Sender: TObject);
    procedure AttachToDesigner(Form: TCustomForm; Page: TWinControl);
    function Floating: Boolean;
    function Collapsed: Boolean;
    function HasComponents: Boolean;
    procedure ApplyShape;
    procedure PlaceFloat(W,H: Integer);
    procedure Follow(Form: TCustomForm);
    procedure FollowedMoved(Sender: TObject);
    procedure PlaceToggle;
    procedure ToggleClick(Sender: TObject);
    procedure MenuButtonClick(Sender: TObject);
    function ButtonWidth(B: TSpeedButton): Integer;
    procedure PlaceTools;
    function Flow(Span: Integer): TSize;
    function Designer: TComponentEditorDesigner;
    function Px(N: Integer): Integer;
    function Current: TComponent;
    function ColumnAt(X: Integer): Integer;
    function TrayShowing: Boolean;
    procedure Sync;
    procedure RefreshItems;
    function MembersChanged(Root: TComponent): Boolean;
    procedure RebuildEntries(Root: TComponent);
    procedure SyncSelection;
    procedure Layout;
    procedure Arrange;
    procedure DrawSurface(Sender: TObject);
    procedure TrayMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X,Y: Integer);
    procedure TrayMouseMove(Sender: TObject; Shift: TShiftState; X,Y: Integer);
    procedure TrayMouseUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X,Y: Integer);
    procedure DoubleClick(Sender: TObject);
    procedure SelectItem(Index: Integer; Shift: TShiftState);
    procedure FocusAdded(C: TComponent);
    procedure InsertPalette;
    procedure ShowKeyboardMenu;
    procedure BuildMenu(Sender: TObject);
    procedure MenuClick(Sender: TObject);
    procedure Command(ID: Integer);
    procedure ReleaseDesigner;
    procedure ClearItems;
  protected
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
  end;

  TManager = class(TComponent)
  private
    Visibility: TTrayVisibility;
    PreviousPopup: TNotifyEvent;
    Timer: TTimer;
    Filtered, WantFilter, Busy, FromPalette, DropPending, GridPlace: Boolean;
    FilterHost: TTrayWindow;
    Hooked, Queued, SinglePlacement: Boolean;
    Pending: TComponent;
    procedure ConnectHook;
    procedure Added(P: TPersistent; Select: Boolean);
    procedure QueueSync;
    procedure SelectionChanged(const Selection: TPersistentSelectionList);
    procedure Deleted(P: Pointer);
    procedure DeferredSync(Data: PtrInt);
    procedure SelectAllOnForm(Sender: TObject);
    procedure ToggleOnForm(Sender: TObject);
    procedure DesignerPopup(Sender: TObject);
    procedure Tick(Sender: TObject);
    procedure Vote(R: TRegisteredComponent; var Value: Integer);
    procedure UserInput(Sender: TObject; var Msg: TLMessage);
    procedure PlaceInGrid(C: TComponent);
    procedure KeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure Changed(ADirty: Boolean = True);
    procedure Settings(Load: Boolean);
  protected
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
  end;

var
  Manager: TManager;
  TrayWindow: TTrayWindow;
  Opt: TOptions;

procedure ShowTrayWindow(Sender: TObject); forward;

function FindObjectInspector: TObjectInspectorDlg;
var I: Integer;
begin
  for I:=0 to Screen.CustomFormCount-1 do
    if Screen.CustomForms[I] is TObjectInspectorDlg then
      Exit(TObjectInspectorDlg(Screen.CustomForms[I]));
  Result:=nil;
  if IDEWindowCreators<>nil then
    Result:=IDEWindowCreators.GetForm(DefaultObjectInspectorName,True) as TObjectInspectorDlg;
end;

procedure SetDesignerSelection(S: TPersistentSelectionList);
var OI: TObjectInspectorDlg;
begin
  OI:=FindObjectInspector;
  if (OI<>nil) and Assigned(OI.OnSelectPersistentsInOI) then
  begin
    OI.Selection:=S;
    OI.OnSelectPersistentsInOI(OI);
  end
  else GlobalDesignHook.SetSelection(S);
end;

procedure TTraySearch.EditKeyDown(var Key: Word; Shift: TShiftState);
var Caret,From: Integer;
begin
  if (Key<>VK_BACK) or (Shift<>[ssCtrl]) then
  begin
    inherited EditKeyDown(Key,Shift);
    Exit;
  end;
  Key:=0;
  if SelLength=0 then
  begin
    Caret:=SelStart;
    From:=WordStart(UTF8Decode(Text),Caret);
    SelStart:=From;
    SelLength:=Caret-From;
  end;
  if SelLength>0 then SelText:='';
end;

procedure TTraySearch.EditKeyPress(var Key: Char);
begin
  if Key=#127 then Key:=#0
  else inherited EditKeyPress(Key);
end;

procedure TTraySearch.SortAndFilter;
begin
end;

procedure TTraySearch.ApplyFilterCore;
begin
end;

procedure TTraySearch.MoveNext(ASelect: Boolean);
begin
end;

procedure TTraySearch.MovePrev(ASelect: Boolean);
begin
end;

procedure TTraySearch.MovePageUp(ASelect: Boolean);
begin
end;

procedure TTraySearch.MovePageDown(ASelect: Boolean);
begin
end;

procedure TTraySearch.MoveHome(ASelect: Boolean);
begin
end;

procedure TTraySearch.MoveEnd(ASelect: Boolean);
begin
end;

function TTraySearch.ReturnKeyHandled: Boolean;
begin
  Result:=False;
end;

procedure TTraySearch.StoreSelection;
begin
end;

procedure TTraySearch.RestoreSelection;
begin
end;

function Eligible(R: TRegisteredComponent): Boolean;
begin
  Result := (R<>nil) and (R.OrigPageName<>'') and
    not R.ComponentClass.InheritsFrom(TControl) and
    not R.ComponentClass.InheritsFrom(TMenuItem) and
    not R.ComponentClass.InheritsFrom(TBasicAction);
end;

function ValidDesigner(D: TIDesigner): TComponentEditorDesigner;
var F: TCustomForm;
begin
  Result:=nil;
  if not (D is TComponentEditorDesigner) then Exit;
  if not (TComponentEditorDesigner(D).LookupRoot is TWinControl) then Exit;
  F:=TComponentEditorDesigner(D).Form;
  if (F=nil) or (csDestroying in F.ComponentState) or
     not (F.Designer is TComponentEditorDesigner) then Exit;
  Result:=TComponentEditorDesigner(D);
end;

function DockedTarget(out Page: TWinControl): TCustomForm;
var Source: TSourceEditorInterface;
    C: TWinControl;
    Sheet: TTabSheet;
    I: Integer;
begin
  Result:=nil;
  Page:=nil;
  if SourceEditorManagerIntf=nil then Exit;
  Source:=SourceEditorManagerIntf.ActiveEditor;
  if Source=nil then Exit;
  C:=Source.EditorControl;
  while (C<>nil) and not C.ClassNameIs('TSourcePageControl') do C:=C.Parent;
  if (C=nil) or (csDestroying in C.ComponentState) or not C.Showing then Exit;
  Sheet:=TPageControl(C).ActivePage;
  if (Sheet=nil) or not Sheet.Showing then Exit;
  for I:=0 to Sheet.ControlCount-1 do
    if Sheet.Controls[I].ClassType=TLabel then Exit;
  for I:=0 to Screen.CustomFormCount-1 do
    if (Screen.CustomForms[I].Designer<>nil) and
       Sheet.IsParentOf(Screen.CustomForms[I]) then
    begin
      Page:=Sheet;
      Exit(Screen.CustomForms[I]);
    end;
end;

function ActiveTarget(out Page: TWinControl): TCustomForm;
var F: TCustomForm;
begin
  Result:=nil;
  Page:=nil;
  if not Opt.Enabled then Exit;
  Result:=DockedTarget(Page);
  if Result=nil then
  begin
    if (GlobalDesignHook=nil) or (FormEditingHook=nil) or
       not (GlobalDesignHook.LookupRoot is TComponent) then Exit;
    F:=FormEditingHook.GetDesignerForm(GlobalDesignHook.LookupRoot);
    if (F=nil) or (F.Parent<>nil) or not F.Showing or
       (F.WindowState=wsMinimized) then Exit;
    Result:=F;
  end;
  if ValidDesigner(Result.Designer)=nil then
  begin
    Result:=nil;
    Page:=nil;
  end;
end;

function ActiveDesigner: TComponentEditorDesigner;
var Form: TCustomForm;
    Page: TWinControl;
begin
  Form:=ActiveTarget(Page);
  if Form=nil then Exit(nil);
  Result:=ValidDesigner(Form.Designer);
end;

function Listable(C: TComponent): Boolean;
begin
  Result:=not ((C is TControl) or (C is TMenuItem) or (C is TBasicAction) or
    (C.Name='') or (csSubComponent in C.ComponentStyle) or
    (csDestroying in C.ComponentState) or C.HasParent);
end;

function TTrayVisibility.DrawNonVisualComponents(ALookupRoot: TComponent): Boolean;
var
  Root: TComponent;
  D: TComponentEditorDesigner;
begin
  Result:=(Previous=nil) or Previous.DrawNonVisualComponents(ALookupRoot);
  if not Result or (Manager=nil) or Opt.Icons or (TrayWindow=nil) or
     not TrayWindow.TrayShowing then Exit;
  D:=TrayWindow.Designer;
  if (D=nil) or not TrayWindow.HasOriginalIcons then Exit;
  Root:=ALookupRoot;
  while (Root<>nil) and (csInline in Root.ComponentState) and
        (Root.Owner is TWinControl) do Root:=Root.Owner;
  if D.LookupRoot=Root then Result:=False;
end;

function TTrayWindow.OnCanvas(C: TControl): Boolean;
var P: TWinControl;
begin
  Result:=False;
  if (Host=nil) or (C=nil) then Exit;
  if (C=Host) or Host.IsParentOf(C) then Exit(True);
  if (Parent=nil) or Floating then Exit;
  P:=Host.Parent;
  while (P<>nil) and (P.Parent<>Parent) do P:=P.Parent;
  Result:=(P<>nil) and ((C=P) or P.IsParentOf(C));
end;

procedure TTrayWindow.LeaveTraySelection;
var S: TPersistentSelectionList;
    I,N: Integer;
    D: TComponentEditorDesigner;
begin
  D:=Designer;
  if (D=nil) or (GlobalDesignHook=nil) or
     (GlobalDesignHook.LookupRoot<>D.LookupRoot) then Exit;
  S:=TPersistentSelectionList.Create;
  try
    GlobalDesignHook.GetSelection(S);
    N:=S.Count;
    for I:=S.Count-1 downto 0 do
      if not (S[I] is TControl) then S.Delete(I);
    if N=S.Count then Exit;
    if S.Count=0 then S.Add(D.LookupRoot);
    SetDesignerSelection(S);
  finally
    S.Free;
  end;
end;

procedure TTrayWindow.SelectControls(Step: Integer);
var Root,C: TComponent;
    S: TPersistentSelectionList;
    I,Start,Idx: Integer;
    D: TComponentEditorDesigner;
  function Selectable(A: TComponent): Boolean;
  var W: TControl;
  begin
    Result:=False;
    if not (A is TControl) or (csDestroying in A.ComponentState) then Exit;
    W:=TControl(A);
    if (csNoDesignSelectable in W.ControlStyle) or (W.Parent=nil) then Exit;
    while W<>nil do
    begin
      if csNoDesignVisible in W.ControlStyle then Exit;
      if W=Root then Exit(True);
      W:=W.Parent;
    end;
  end;
begin
  D:=Designer;
  if (D=nil) or (GlobalDesignHook=nil) then Exit;
  Root:=D.LookupRoot;
  S:=TPersistentSelectionList.Create;
  try
    Start:=IfThen(Step<0,0,-1);
    if Step<>0 then
    begin
      GlobalDesignHook.GetSelection(S);
      if (S.Count=1) and (S[0] is TComponent) and
         (TComponent(S[0]).Owner=Root) then Start:=TComponent(S[0]).ComponentIndex;
      S.Clear;
    end;
    for I:=0 to Root.ComponentCount-1 do
    begin
      if Step=0 then Idx:=I
      else Idx:=(Start+Step*(I+1)+Root.ComponentCount) mod Root.ComponentCount;
      C:=Root.Components[Idx];
      if not Selectable(C) then Continue;
      S.Add(C);
      if Step<>0 then Break;
    end;
    if S.Count=0 then S.Add(Root);
    SetDesignerSelection(S);
  finally
    S.Free;
  end;
end;

procedure TManager.SelectAllOnForm(Sender: TObject);
begin
  if (Sender is TIDEMenuItem) and (TrayWindow<>nil) and (TrayWindow.Designer<>nil) then
    TrayWindow.SelectControls(0);
end;

procedure TManager.ToggleOnForm(Sender: TObject);
begin
  if (Sender is TIDEMenuItem) and (TrayWindow<>nil) and (TrayWindow.Designer<>nil) then
    TrayWindow.Command(cmdIcons);
end;

procedure TManager.DesignerPopup(Sender: TObject);
var All,Icons: TIDEMenuItem;
    D: TComponentEditorDesigner;
begin
  if Assigned(PreviousPopup) then PreviousPopup(Sender);
  if not (Sender is TPopupMenu) or (DesignerMenuRoot=nil) or
     (DesignerMenuRoot.MenuItem<>TPopupMenu(Sender).Items) or
     (DesignerMenuSectionClipboard=nil) or (DesignerMenuSectionMisc=nil) then Exit;
  All:=DesignerMenuSectionClipboard.FindByName('Select All');
  Icons:=DesignerMenuSectionMisc.FindByName('Show non visual components');
  if (All=nil) or not Assigned(All.OnClick) or (TrayWindow=nil) or
     not TrayWindow.TrayShowing then Exit;
  D:=TrayWindow.Designer;
  if (D=nil) or (TMethod(All.OnClick).Data<>Pointer(D)) then Exit;
  if not Opt.Icons then All.OnClick:=@SelectAllOnForm;
  if (Icons<>nil) and (TMethod(Icons.OnClick).Data=Pointer(D)) then
    Icons.OnClick:=@ToggleOnForm;
end;

procedure TManager.Settings(Load: Boolean);
var C: TConfigStorage;
    I: Integer;
  procedure Number(const Path: string; var V: Integer; Lo,Hi: Integer);
  begin
    if Load then V:=EnsureRange(C.GetValue(Path,V),Lo,Hi)
    else C.SetValue(Path,V);
  end;
  procedure Flag(const Path: string; var V: Boolean);
  begin
    if Load then V:=C.GetValue(Path,V) else C.SetValue(Path,V);
  end;
begin
  if not Assigned(GetIDEConfigStorage) then Exit;
  C:=GetIDEConfigStorage(ConfigFile,Load);
  try
    Number('View',Opt.View,0,2);
    Number('Group',Opt.Group,0,3);
    Number('Sort',Opt.Sort,0,3);
    for I:=0 to 4 do Number('Columns/'+Columns[I],Opt.Col[I],44,1600);
    Flag('ShowIcons',Opt.Icons);
    Flag('FilterPalette',Opt.Filter);
    Flag('Enabled',Opt.Enabled);
    Flag('SearchRight',Opt.SearchRight);
    Flag('LockSort',Opt.LockSort);
    Flag('ShowSearch',Opt.ShowSearch);
    Flag('Collapsed',Opt.Collapsed);
    Flag('StartCollapsed',Opt.StartCollapsed);
    Number('SearchBoxWidth',Opt.SearchWidth,0,4000);
    Number('SearchBoxOffset',Opt.SearchOffset,0,4000);
    Number('Height',Opt.TrayHeight,36,2000);
    if not Load then C.WriteToDisk;
  finally
    C.Free;
  end;
end;

constructor TManager.Create(AOwner: TComponent);
var I: Integer;
begin
  inherited Create(AOwner);
  Opt.Enabled:=True;
  Opt.ShowSearch:=True;
  Opt.TrayHeight:=120;
  Opt.Filter:=True;
  Opt.SearchWidth:=SearchCompact;
  for I:=0 to 4 do Opt.Col[I]:=146;
  try Settings(True); except on E: Exception do Application.HandleException(Self); end;
  Visibility:=TTrayVisibility.Create;
  Visibility.Previous:=IDEComponentsMaster;
  IDEComponentsMaster:=Visibility;
  PreviousPopup:=OnMenuPopupHandler;
  OnMenuPopupHandler:=@DesignerPopup;
  Application.AddOnUserInputHandler(@UserInput);
  Application.AddOnKeyDownBeforeHandler(@KeyDown);
  ConnectHook;
  Timer:=TTimer.Create(Self);
  Timer.Interval:=180;
  Timer.OnTimer:=@Tick;
  Timer.Enabled:=True;
end;

destructor TManager.Destroy;
begin
  if Timer<>nil then Timer.Enabled:=False;
  Application.RemoveAsyncCalls(Self);
  if Hooked and (GlobalDesignHook<>nil) then
  begin
    GlobalDesignHook.RemoveHandlerPersistentAdded(@Added);
    GlobalDesignHook.RemoveHandlerSetSelection(@SelectionChanged);
    GlobalDesignHook.RemoveHandlerPersistentDeleted(@Deleted);
  end;
  if (Visibility<>nil) and (IDEComponentsMaster=Visibility) then
    IDEComponentsMaster:=Visibility.Previous;
  if OnMenuPopupHandler=@DesignerPopup then
  begin
    OnMenuPopupHandler:=PreviousPopup;
    if csDestroying in Application.ComponentState then OnMenuPopupHandler:=nil;
  end;
  Visibility.Free;
  Application.RemoveOnUserInputHandler(@UserInput);
  Application.RemoveOnKeyDownBeforeHandler(@KeyDown);
  if Filtered and (IDEComponentPalette<>nil) then
  begin
    IDEComponentPalette.RemoveHandlerVoteVisibility(@Vote);
    if not Application.Terminated then IDEComponentPalette.Update(True);
  end;
  if (TrayWindow<>nil) and not (csDestroying in TrayWindow.ComponentState) then
  begin
    TrayWindow.ReleaseDesigner;
    TrayWindow.Arrange;
  end;
  FilterHost:=nil;
  DropPending:=False;
  Manager:=nil;
  inherited Destroy;
end;

procedure TManager.Changed(ADirty: Boolean = True);
begin
  if ADirty and (TrayWindow<>nil) then TrayWindow.Dirty:=True;
  if not Opt.Filter then WantFilter:=False;
  Settings(False);
end;

procedure TManager.Vote(R: TRegisteredComponent; var Value: Integer);
begin
  if not Eligible(R) then Value:=-1000;
end;

procedure TManager.ConnectHook;
begin
  if Hooked or (GlobalDesignHook=nil) then Exit;
  GlobalDesignHook.AddHandlerPersistentAdded(@Added);
  GlobalDesignHook.AddHandlerSetSelection(@SelectionChanged);
  GlobalDesignHook.AddHandlerPersistentDeleted(@Deleted);
  Hooked:=True;
end;

procedure TManager.Notification(AComponent: TComponent; Operation: TOperation);
begin
  if (Operation=opRemove) and (AComponent=Pending) then Pending:=nil;
  inherited Notification(AComponent,Operation);
end;

procedure TManager.Added(P: TPersistent; Select: Boolean);
var C: TComponent;
begin
  if not (P is TComponent) or (P is TControl) or (IDEComponentPalette=nil) then Exit;
  C:=TComponent(P);
  if not (C.Owner is TWinControl) or (csLoading in C.Owner.ComponentState)
     or (csSubComponent in C.ComponentStyle) or C.HasParent
     or not Eligible(IDEComponentPalette.FindRegComponent(C.ClassType)) then Exit;
  if GridPlace and (IDEComponentPalette.Selected<>nil) and
     (IDEComponentPalette.Selected.ComponentClass=C.ClassType) then PlaceInGrid(C);
  if Pending<>nil then Pending.RemoveFreeNotification(Self);
  Pending:=C;
  SinglePlacement:=Select;
  Pending.FreeNotification(Self);
  QueueSync;
end;

procedure TManager.SelectionChanged(const Selection: TPersistentSelectionList);
begin
  QueueSync;
end;

procedure TManager.Deleted(P: Pointer);
begin
  if TrayWindow<>nil then
  begin
    if Pointer(TrayWindow.AnchorComponent)=P then TrayWindow.AnchorComponent:=nil;
    TrayWindow.Dirty:=True;
  end;
  QueueSync;
end;

procedure TManager.QueueSync;
begin
  if not Queued and (Timer<>nil) and not Application.Terminated then
  begin
    Queued:=True;
    Application.QueueAsyncCall(@DeferredSync,PtrInt(Timer));
  end;
end;

procedure TManager.DeferredSync(Data: PtrInt);
begin
  Queued:=False;
  if Data=PtrInt(Timer) then Tick(Timer);
end;

procedure TManager.Tick(Sender: TObject);
var D: TComponentEditorDesigner;
    P: TWinControl;
    Form: TCustomForm;
begin
  if (Sender<>Timer) or Busy or Application.Terminated or
     (ActivePopupMenu<>nil) or (FormEditingHook=nil) or
     (GlobalDesignHook=nil) or (IDEComponentPalette=nil) or
     (Application.ModalLevel>0) then Exit;
  ConnectHook;
  Busy:=True;
  try
    Form:=ActiveTarget(P);
    if (Form<>nil) and (TrayWindow=nil) then TrayWindow:=TTrayWindow.Create(Self);
    if TrayWindow<>nil then
    begin
      TrayWindow.AttachToDesigner(Form,P);
      TrayWindow.Sync;
    end;
    if (Pending<>nil) and (TrayWindow<>nil) and TrayWindow.TrayShowing then
    begin
      D:=TrayWindow.Designer;
      if (D<>nil) and (Pending.Owner=D.LookupRoot) then
      begin
        Pending.RemoveFreeNotification(Self);
        TrayWindow.FocusAdded(Pending);
        Pending:=nil;
      end;
    end;
    if (Pending<>nil) and not Queued then
    begin
      Pending.RemoveFreeNotification(Self);
      Pending:=nil;
    end;
    if (FilterHost=nil) or not FilterHost.TrayShowing then WantFilter:=False;
    if DropPending then
    begin
      DropPending:=False;
      if (TrayWindow<>nil) and TrayWindow.TrayShowing then TrayWindow.InsertPalette;
    end;
    if Filtered<>WantFilter then
    begin
      Filtered:=WantFilter;
      if Filtered and not Eligible(IDEComponentPalette.Selected) then
        IDEComponentPalette.Selected:=nil;
      if Filtered then IDEComponentPalette.AddHandlerVoteVisibility(@Vote,True)
      else IDEComponentPalette.RemoveHandlerVoteVisibility(@Vote);
      IDEComponentPalette.Update(True);
    end;
  finally
    Busy:=False;
  end;
end;

procedure TManager.PlaceInGrid(C: TComponent);
var Root: TWinControl;
    Other: TComponent;
    Taken: array of TPoint;
    P: TPoint;
    I,N,L,T: Integer;

  function Scaled(Value: Integer): Integer;
  begin
    Result:=MulDiv(Value,Screen.PixelsPerInch,96);
  end;

begin
  Root:=TWinControl(C.Owner);
  SetLength(Taken,Root.ComponentCount);
  N:=0;
  for I:=0 to Root.ComponentCount-1 do
  begin
    Other:=Root.Components[I];
    if (Other=C) or (Other is TControl) or Other.HasParent or
       (csSubComponent in Other.ComponentStyle) then Continue;
    GetComponentLeftTopOrDesignInfo(Other,L,T);
    Taken[N]:=Point(L,T);
    Inc(N);
  end;
  SetLength(Taken,N);
  P:=FreeSlot(Taken,Size(Root.ClientWidth,Root.ClientHeight),
    Point(Scaled(20),Scaled(8)),Point(Scaled(64),Scaled(48)),Scaled(24)+4);
  SetComponentLeftTopOrDesignInfo(C,P.X,P.Y);
  Root.Invalidate;
end;

procedure TManager.UserInput(Sender: TObject; var Msg: TLMessage);
var P: TPoint;
    C: TControl;
begin
  if Application.ModalLevel>0 then Exit;
  if Msg.Msg=CN_KEYDOWN then
  begin
    if not (Sender is TControl) then Exit;
    if csDesigning in TControl(Sender).ComponentState then
    begin
      WantFilter:=False;
      if (TLMKey(Msg).CharCode=VK_TAB) or (TLMKey(Msg).CharCode=VK_A) then
      begin
        KeyDown(Sender,TLMKey(Msg).CharCode,GetKeyShiftState);
        if TLMKey(Msg).CharCode=0 then Msg.Result:=1;
      end;
      Exit;
    end;
  end
  else if (Msg.Msg<>LM_KEYDOWN) and (Msg.Msg<>LM_LBUTTONDOWN) and
     (Msg.Msg<>LM_RBUTTONDOWN) and (Msg.Msg<>LM_LBUTTONUP) then Exit;
  P:=Mouse.CursorPos;
  if Msg.Msg=LM_LBUTTONUP then
  begin
    if not FromPalette then Exit;
    FromPalette:=False;
    if (TrayWindow<>nil) and TrayWindow.TrayShowing and
       PtInRect(TrayWindow.ClientRect,TrayWindow.ScreenToClient(P)) then
      DropPending:=True;
    Exit;
  end;
  if ((Msg.Msg=LM_KEYDOWN) or (Msg.Msg=CN_KEYDOWN)) and (Sender is TControl) then
    C:=TControl(Sender)
  else C:=FindControlAtPosition(P,True);
  if Msg.Msg=LM_LBUTTONDOWN then
  begin
    FromPalette:=(C is TSpeedButton) and (Pos('PaletteBtn',C.Name)=1);
    GridPlace:=((C=nil) or not (csDesigning in C.ComponentState)) and
      not ((Sender is TControl) and (csDesigning in TControl(Sender).ComponentState));
  end;
  while C<>nil do
  begin
    if (TrayWindow<>nil) and ((C=TrayWindow) or TrayWindow.IsParentOf(C)) then Exit;
    if (TrayWindow<>nil) and (C=TrayWindow.Host) then
    begin
      WantFilter:=False;
      if ((Msg.Msg=LM_LBUTTONDOWN) or (Msg.Msg=LM_RBUTTONDOWN)) and
         not Opt.Icons then TrayWindow.LeaveTraySelection;
    end;
    if (TrayWindow<>nil) and (Msg.Msg=LM_LBUTTONDOWN) and
       C.ClassNameIs('TComponentListForm') then TrayWindow.LeaveTraySelection;
    if (csDesigning in C.ComponentState) or C.ClassNameIs('TIDESynEditor') or
       C.ClassNameIs('TResizer') or C.ClassNameIs('TSourcePageControl') then
      WantFilter:=False;
    C:=C.Parent;
  end;
end;

procedure TManager.KeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
var ID: Integer;
begin
  if Application.ModalLevel>0 then Exit;
  if (TrayWindow=nil) or not TrayWindow.TrayShowing or
     (TrayWindow.Designer=nil) then Exit;
  if Sender=TrayWindow.NameEdit then
  begin
    if (Key=VK_ESCAPE) or (Key=VK_RETURN) then
    begin
      ID:=Key;
      Key:=0;
      TrayWindow.FinishRename(ID=VK_RETURN);
      if TrayWindow.Scroll.CanFocus then TrayWindow.Scroll.SetFocus;
    end;
    Exit;
  end;
  if (Key=VK_A) and (Shift=[ssCtrl]) and (Sender is TControl) and
     TrayWindow.SearchEdit.IsParentOf(TControl(Sender)) then
  begin
    Key:=0;
    TrayWindow.SearchEdit.SelectAll;
    Exit;
  end;
  if (Sender<>TrayWindow.Scroll) and (Sender<>TrayWindow) then
  begin
    if Opt.Icons or not (Sender is TControl) or
       not TrayWindow.OnCanvas(TControl(Sender)) then Exit;
    if (Key=VK_TAB) and ((Shift=[]) or (Shift=[ssShift])) then
    begin
      Key:=0;
      TrayWindow.SelectControls(IfThen(ssShift in Shift,-1,1));
    end
    else if (Key=VK_A) and (Shift=[ssCtrl]) then
    begin
      Key:=0;
      TrayWindow.SelectControls(0);
    end;
    Exit;
  end;
  if ((Key=VK_F10) and (Shift=[ssShift])) or (Key=VK_APPS) then
  begin
    Key:=0;
    TrayWindow.ShowKeyboardMenu;
    Exit;
  end;
  ID:=0;
  if Shift=[ssCtrl] then
    case Key of
      VK_A: ID:=cmdAll;
      VK_H: ID:=cmdIcons;
      VK_C: ID:=cmdCopy;
      VK_X: ID:=cmdCut;
      VK_V: ID:=cmdPaste;
    end
  else if (Shift=[]) or (Shift=[ssShift]) then
    case Key of
      VK_HOME,VK_END,VK_LEFT,VK_RIGHT,VK_UP,VK_DOWN:
        begin
          TrayWindow.Navigate(Key,Shift);
          Key:=0;
        end;
      VK_ESCAPE:
        begin
          if TrayWindow.Selecting then
          begin
            TrayWindow.Selecting:=False;
            TrayWindow.Surface.Invalidate;
          end
          else TrayWindow.SelectItem(-1,[]);
          Key:=0;
        end;
      VK_DELETE: ID:=cmdDelete;
      VK_RETURN: ID:=cmdEdit;
      VK_F2: ID:=cmdRename;
    end;
  if ID<>0 then
  begin
    Key:=0;
    TrayWindow.Command(ID);
  end;
end;

procedure TTrayWindow.MoveMarquee(X,Y: Integer);
begin
  Marquee:=Rect(Min(X,DragOrigin.X),Min(Y,DragOrigin.Y),
    Max(X,DragOrigin.X),Max(Y,DragOrigin.Y));
  Surface.Invalidate;
end;

procedure TTrayWindow.FinishMarquee;
var S: TPersistentSelectionList;
    I: Integer;
    D: TComponentEditorDesigner;
begin
  if not Selecting then Exit;
  D:=Designer;
  if D=nil then
  begin
    Selecting:=False;
    Exit;
  end;
  RefreshItems;
  if not Selecting then Exit;
  S:=TPersistentSelectionList.Create;
  try
    FocusIndex:=-1;
    for I:=0 to High(Entries) do
      if Highlighted(I) then
      begin
        S.Add(Entries[I].Comp);
        FocusIndex:=I;
      end;
    Selecting:=False;
    if S.Count=0 then S.Add(D.LookupRoot)
    else AnchorComponent:=Entries[FocusIndex].Comp;
    SetDesignerSelection(S);
  finally
    S.Free;
  end;
  if Designer<>nil then RefreshItems;
  Surface.Invalidate;
end;

function TTrayWindow.Highlighted(Index: Integer): Boolean;
var Overlap: TRect;
begin
  Result:=Entries[Index].Selected;
  if not Selecting then Exit;
  if not ExtendSelection then Result:=False;
  Overlap:=Rect(0,0,0,0);
  if IntersectRect(Overlap,Entries[Index].Box,Marquee) then Result:=not Result;
end;

procedure LabelIn(C: TCanvas; R: TRect; const S: string; Center: Boolean=False);
var Flags: Cardinal;
begin
  Flags:=DT_SINGLELINE or DT_VCENTER or DT_END_ELLIPSIS or DT_NOPREFIX;
  if Center then Flags:=Flags or DT_CENTER;
  C.Brush.Style:=bsClear;
  DrawText(C.Handle,PChar(S),Length(S),R,Flags);
  C.Brush.Style:=bsSolid;
end;

procedure TTrayWindow.DrawSurface(Sender: TObject);
var C: TCanvas;
    I,J,X,Y,N: Integer;
    R,B,Clip: TRect;
    TrayFocused: Boolean;
begin
  C:=TPaintBox(Sender).Canvas;
  C.Font.Assign(Font);
  C.Font.Color:=clWindowText;
  C.Brush.Color:=clWindow;
  Clip:=C.ClipRect;
  C.FillRect(Clip);
  if Length(Entries)=0 then
  begin
    C.Font.Color:=clGrayText;
    R:=Rect(Px(8),Px(8),Max(Px(9),Surface.Width-Px(8)),Px(40));
    if Designer=nil then LabelIn(C,R,'No active form designer.')
    else if Trim(SearchEdit.Text)<>'' then LabelIn(C,R,'No matches.')
    else LabelIn(C,R,'No non-visual components.');
    Exit;
  end;
  TrayFocused:=Scroll.Focused or Focused;
  if Opt.View=2 then
  begin
    X:=0;
    for J:=0 to High(Columns) do
    begin
      R:=Rect(X,0,X+Px(Opt.Col[J]),HeaderSize);
      C.Brush.Color:=clBtnFace;
      C.FillRect(R);
      C.Pen.Color:=clBtnShadow;
      C.Line(R.Right-1,Px(3),R.Right-1,R.Bottom-Px(3));
      Inc(R.Left,Px(7));
      C.Font.Color:=clBtnText;
      LabelIn(C,R,Columns[J]);
      X:=R.Right;
    end;
  end;
  N:=IconSize;
  for I:=0 to High(Entries) do
  begin
    B:=Entries[I].Box;
    if B.Bottom<Clip.Top then Continue;
    if B.Top-HeaderSize>Clip.Bottom then Break;
    if Entries[I].GroupSize>0 then
    begin
      R:=Rect(Px(7),B.Top-HeaderSize,Surface.Width,B.Top);
      C.Font.Color:=clWindowText;
      C.Font.Style:=[fsBold];
      LabelIn(C,R,Format('%s (%d)',[Entries[I].Data[Opt.Group],Entries[I].GroupSize]));
      C.Font.Style:=[];
    end;
    C.Font.Color:=clWindowText;
    C.Pen.Color:=clBtnShadow;
    if Highlighted(I) then
    begin
      if TrayFocused then
      begin
        C.Brush.Color:=clHighlight;
        C.Font.Color:=clHighlightText;
      end
      else
      begin
        C.Brush.Color:=clBtnFace;
        C.Font.Color:=clBtnText;
      end;
      if not TrayFocused then C.Pen.Color:=clHighlight;
    end
    else if Hot=I then
    begin
      C.Brush.Color:=clBtnFace;
      C.Font.Color:=clBtnText;
    end
    else C.Brush.Color:=clWindow;
    C.Rectangle(B);
    X:=B.Left+Px(7);
    Y:=B.Top+(RowSize-N) div 2;
    if Opt.View=0 then
    begin
      if Entries[I].Glyph24>=0 then
        IDEImages.Images_24.DrawForPPI(C,X,Y,Entries[I].Glyph24,24,Px(96),1.0);
    end
    else
    begin
      if Entries[I].Glyph16>=0 then
        IDEImages.Images_16.DrawForPPI(C,X,Y,Entries[I].Glyph16,16,Px(96),1.0);
    end;
    R:=B;
    R.Left:=X+N+Px(6);
    if Opt.View<>2 then
    begin
      Dec(R.Right,Px(6));
      LabelIn(C,R,Entries[I].Data[0]);
    end
    else
      for J:=0 to High(Columns) do
      begin
        Inc(B.Left,Px(Opt.Col[J]));
        R.Right:=B.Left-Px(4);
        LabelIn(C,R,Entries[I].Data[J]);
        R.Left:=B.Left+Px(7);
      end;
  end;
  if Selecting and not IsRectEmpty(Marquee) then
  begin
    C.Brush.Style:=bsClear;
    C.Pen.Color:=clHighlight;
    C.Pen.Style:=psDot;
    C.Rectangle(Marquee);
    C.Pen.Style:=psSolid;
    C.Brush.Style:=bsSolid;
  end;
  if ItemDrag then DrawDropMark(C);
end;

procedure TTrayWindow.DrawDropMark(C: TCanvas);
var B: TRect;
    I,X: Integer;
    P: TPoint;
begin
  if (DropAt<0) or (Length(Entries)=0) then Exit;
  P:=Surface.ScreenToClient(Mouse.CursorPos);
  I:=DropAt;
  if (I>0) and ((I>High(Entries)) or
     (I<DropSlot(Entries,P,Opt.View=2)) or
     ((Opt.View<>2) and (P.Y<Entries[I].Box.Top))) then Dec(I);
  B:=Entries[I].Box;
  C.Brush.Color:=clHighlight;
  if Opt.View=2 then
  begin
    if I<DropAt then X:=B.Bottom else X:=B.Top;
    C.FillRect(Rect(0,X-Px(1),Surface.Width,X+Px(1)));
  end
  else
  begin
    if I<DropAt then X:=B.Right+Px(2) else X:=B.Left-Px(2);
    C.FillRect(Rect(X-Px(1),B.Top,X+Px(1),B.Bottom));
  end;
end;

function TTrayWindow.CanReorder: Boolean;
var I: Integer;
begin
  Result:=True;
  for I:=0 to High(Entries) do
    if (csAncestor in Entries[I].Comp.ComponentState) and
       ((Opt.Sort<>0) or Entries[I].Selected) then Exit(False);
  if Opt.Sort<>0 then Result:=not Opt.LockSort;
end;

procedure TTrayWindow.DragTo(X,Y: Integer);
var ViewY,Step: Integer;
begin
  ViewY:=Y-Scroll.VertScrollBar.Position;
  Step:=0;
  if ViewY<Px(8) then Step:=-RowSize div 2
  else if ViewY>Scroll.ClientHeight-Px(8) then Step:=RowSize div 2;
  if Step<>0 then
  begin
    Scroll.VertScrollBar.Position:=Scroll.VertScrollBar.Position+Step;
    Y:=Surface.ScreenToClient(Mouse.CursorPos).Y;
  end;
  if not CanReorder then DropAt:=-1
  else DropAt:=ClampSlot(Entries,DropSlot(Entries,Point(X,Y),Opt.View=2),Opt.Group);
  if DropAt<0 then Surface.Cursor:=crNoDrop
  else Surface.Cursor:=crDrag;
  Surface.Invalidate;
end;

procedure TTrayWindow.CancelDrag;
begin
  PressIndex:=-1;
  DropAt:=-1;
  CollapseOnUp:=False;
  if not ItemDrag then Exit;
  ItemDrag:=False;
  Surface.Cursor:=crDefault;
  Surface.Invalidate;
end;

procedure TTrayWindow.Drop;
var D: TComponentEditorDesigner;
    Slot: Integer;
    Reordered: Boolean;
begin
  Slot:=DropAt;
  CancelDrag;
  D:=Designer;
  if (Slot<0) or (D=nil) or (D<>ActiveDesigner) then Exit;
  RefreshItems;
  if not CanReorder or not DropMoves(Entries,Slot,Opt.Group) then Exit;
  Reordered:=False;
  if Opt.Sort<>0 then
  begin
    Reordered:=ApplyDisplayOrder(Entries,Opt.Group);
    Opt.Sort:=0;
    if Manager<>nil then Manager.Changed(False);
  end;
  if MoveSelected(Entries,Slot,Opt.Group) then Reordered:=True;
  Dirty:=True;
  if not Reordered then
  begin
    RefreshItems;
    Exit;
  end;
  D.Modified;
  Dirty:=True;
  RefreshItems;
  if FindObjectInspector<>nil then FindObjectInspector.FillComponentList(True);
end;

function TTrayWindow.SearchSpace: Integer;
begin
  Result:=Max(1,ClientWidth-ButtonWidth(FoldButton)-ButtonWidth(MenuButton)-Px(36));
end;

function TTrayWindow.SearchFirst: Integer;
begin
  Result:=FoldButton.Left+FoldButton.Width+Px(15);
end;

procedure TTrayWindow.LayoutSearch;
var W,H,X,Slack: Integer;

  procedure Paint(Grip: TTrayGrip; Touching: Boolean);
  begin
    if Touching then
    begin
      Grip.BevelOuter:=bvRaised;
      Grip.Color:=clBtnFace;
    end
    else
    begin
      Grip.BevelOuter:=bvNone;
      Grip.Color:=clWindow;
    end;
  end;

begin
  if not SearchBar.Visible then SearchBar.Top:=Splitter.Height;
  SearchBar.Show;
  H:=SearchEdit.Height;
  SearchBar.Height:=H+Px(6);
  PlaceTools;
  SearchEdit.Visible:=Opt.ShowSearch;
  LeftGrip.Visible:=Opt.ShowSearch;
  RightGrip.Visible:=Opt.ShowSearch;
  if Opt.SearchWidth=0 then W:=SearchSpace
  else W:=Min(SearchSpace,Px(Opt.SearchWidth));
  Slack:=SearchSpace-W;
  X:=Min(Slack,Px(Opt.SearchOffset));
  if Opt.SearchRight then X:=Slack-X;
  Inc(X,SearchFirst);
  LeftGrip.SetBounds(X-Px(10),Px(3),Px(5),H);
  SearchEdit.SetBounds(X,Px(3),W,H);
  RightGrip.SetBounds(X+W+Px(5),Px(3),Px(5),H);
  Paint(LeftGrip,X=SearchFirst);
  Paint(RightGrip,X+W=SearchFirst+SearchSpace);
end;

function TTrayWindow.ButtonWidth(B: TSpeedButton): Integer;
var Measure: TBitmap;
begin
  Measure:=TBitmap.Create;
  try
    Measure.SetSize(1,1);
    Measure.Canvas.Font.Assign(Font);
    Measure.Canvas.Font.PixelsPerInch:=Px(96);
    Result:=Measure.Canvas.TextWidth(B.Caption)+Px(IfThen(B.Images=nil,18,30));
  finally
    Measure.Free;
  end;
end;

procedure TTrayWindow.PlaceTools;
var H,M,F: Integer;
begin
  H:=SearchEdit.Height;
  M:=ButtonWidth(MenuButton);
  F:=ButtonWidth(FoldButton);
  FoldButton.SetBounds(Px(3),Px(3),F,H);
  MenuButton.SetBounds(ClientWidth-M-Px(3),Px(3),M,H);
end;

procedure TTrayWindow.MenuButtonClick(Sender: TObject);
var P: TPoint;
begin
  if (Sender<>MenuButton) or (Designer=nil) then Exit;
  ItemMenu:=False;
  RefreshItems;
  P:=MenuButton.ClientToScreen(Point(0,MenuButton.Height));
  TrayMenu.PopUp(P.X,P.Y);
end;

procedure TTrayWindow.GripDown(Sender: TObject; Button: TMouseButton;
  Shift: TShiftState; X,Y: Integer);
begin
  if (Button<>mbLeft) or ((Sender<>LeftGrip) and (Sender<>RightGrip)) then Exit;
  SearchOrigin:=Mouse.CursorPos.X;
  SearchStart:=SearchEdit.Width;
  SearchStartLeft:=SearchEdit.Left;
  ResizingSearch:=True;
  TTrayGrip(Sender).MouseCapture:=True;
end;

procedure TTrayWindow.GripMove(Sender: TObject; Shift: TShiftState; X,Y: Integer);
var Delta,First,Last,A,B,Smallest,Offset: Integer;
begin
  if ((Sender<>LeftGrip) and (Sender<>RightGrip)) or
     not ResizingSearch or not (ssLeft in Shift) then Exit;
  Delta:=Mouse.CursorPos.X-SearchOrigin;
  if Delta=0 then Exit;
  First:=SearchFirst;
  Last:=First+SearchSpace;
  Smallest:=Min(Px(SearchMin),SearchSpace);
  A:=SearchStartLeft;
  B:=A+SearchStart;
  if Sender=LeftGrip then A:=EnsureRange(A+Delta,First,Max(First,B-Smallest))
  else B:=EnsureRange(B+Delta,Min(Last,A+Smallest),Last);
  if A-First<Px(10) then A:=First;
  if Last-B<Px(10) then B:=Last;
  if B-A>=SearchSpace then
  begin
    Opt.SearchWidth:=0;
    Opt.SearchOffset:=0;
  end
  else
  begin
    if A=First then Opt.SearchRight:=False
    else if B=Last then Opt.SearchRight:=True;
    if Opt.SearchRight then Offset:=Last-B else Offset:=A-First;
    Opt.SearchWidth:=MulDiv(B-A,96,Max(1,Px(96)));
    Opt.SearchOffset:=MulDiv(Max(0,Offset),96,Max(1,Px(96)));
  end;
  LayoutSearch;
end;

procedure TTrayWindow.GripUp(Sender: TObject; Button: TMouseButton;
  Shift: TShiftState; X,Y: Integer);
begin
  if ((Sender<>LeftGrip) and (Sender<>RightGrip)) or not ResizingSearch then Exit;
  ResizingSearch:=False;
  TTrayGrip(Sender).MouseCapture:=False;
  if Manager<>nil then Manager.Changed(False);
end;

procedure TTrayWindow.GripDoubleClick(Sender: TObject);
begin
  if (Sender<>LeftGrip) and (Sender<>RightGrip) then Exit;
  ResizingSearch:=False;
  TTrayGrip(Sender).MouseCapture:=False;
  Command(cmdSearchWide);
end;

function TTrayWindow.NewGrip: TTrayGrip;
begin
  Result:=TTrayGrip.Create(Self);
  Result.Parent:=SearchBar;
  Result.BevelOuter:=bvRaised;
  Result.Color:=clBtnFace;
  Result.ParentColor:=False;
  Result.Cursor:=crSizeWE;
  Result.Hint:='Drag to resize, double-click for full width';
  Result.ShowHint:=True;
  Result.OnMouseDown:=@GripDown;
  Result.OnMouseMove:=@GripMove;
  Result.OnMouseUp:=@GripUp;
  Result.OnDblClick:=@GripDoubleClick;
end;

procedure TTrayWindow.SearchChanged(Sender: TObject);
begin
  if (Sender<>SearchEdit) or (csDestroying in ComponentState) then Exit;
  Dirty:=True;
  if Designer=nil then Exit;
  RefreshItems;
  if Trim(SearchEdit.Text)<>'' then DeselectHidden;
  Scroll.VertScrollBar.Position:=0;
  Scroll.HorzScrollBar.Position:=0;
end;

procedure TTrayWindow.TypeToSearch(Sender: TObject; var UTF8Key: TUTF8Char);
var Typed: string;
begin
  if (Sender<>Scroll) or not Opt.ShowSearch or (Designer=nil) or
     (UTF8Key='') or (UTF8Key[1]<=' ') or (UTF8Key=#127) or
     not SearchEdit.CanFocus then Exit;
  Typed:=UTF8Key;
  UTF8Key:='';
  SearchEdit.SetFocus;
  SearchEdit.Text:=SearchEdit.Text+Typed;
  SearchEdit.SelStart:=Length(UTF8Decode(SearchEdit.Text));
  SearchEdit.SelLength:=0;
end;

procedure TTrayWindow.DeselectHidden;
var S: TPersistentSelectionList;
    I,N: Integer;
    D: TComponentEditorDesigner;
begin
  D:=Designer;
  if (D=nil) or (GlobalDesignHook=nil) or
     (GlobalDesignHook.LookupRoot<>D.LookupRoot) then Exit;
  S:=TPersistentSelectionList.Create;
  try
    GlobalDesignHook.GetSelection(S);
    N:=S.Count;
    for I:=S.Count-1 downto 0 do
      if (S[I] is TComponent) and not (S[I] is TControl) and
         (S[I]<>D.LookupRoot) and
         (IndexOfComponent(Entries,TComponent(S[I]))<0) then S.Delete(I);
    if N=S.Count then Exit;
    if S.Count=0 then S.Add(D.LookupRoot);
    SetDesignerSelection(S);
  finally
    S.Free;
  end;
  RefreshItems;
end;

procedure TTrayWindow.PaneMouseDown(Sender: TObject; Button: TMouseButton;
  Shift: TShiftState; X,Y: Integer);
begin
  if Sender=SearchBar then ItemMenu:=False;
end;

procedure TTrayWindow.TrayMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X,Y: Integer);
var I: Integer;
begin
  if (Designer=nil) or (Designer<>ActiveDesigner) then Exit;
  Selecting:=False;
  ItemMenu:=False;
  CancelDrag;
  Application.CancelHint;
  if Manager<>nil then
  begin
    Manager.FilterHost:=Self;
    Manager.WantFilter:=Opt.Filter;
  end;
  if Scroll.CanFocus then Scroll.SetFocus
  else if CanFocus then SetFocus;
  if (Sender=Surface) and (Opt.View=2) and (Y<HeaderSize) and (Button=mbLeft) then
  begin
    DragCol:=ColumnAt(X);
    if DragCol>=0 then
    begin
      DragStart:=Mouse.CursorPos.X;
      DragSize:=Px(Opt.Col[DragCol]);
    end;
    Exit;
  end;
  if (Button=mbLeft) and (IDEComponentPalette.Selected<>nil) then
  begin
    InsertPalette;
    Exit;
  end;
  RefreshItems;
  if Sender=Surface then
  begin
    I:=ItemAt(X,Y);
    if I>=0 then
    begin
      ItemMenu:=True;
      if Button=mbLeft then
      begin
        if Entries[I].Selected and (Shift*[ssShift,ssCtrl,ssDouble]=[]) then
          CollapseOnUp:=True
        else SelectItem(I,Shift);
        if Shift*[ssShift,ssCtrl,ssDouble]=[] then
        begin
          PressIndex:=I;
          PressPoint:=Point(X,Y);
        end;
      end
      else if not Entries[I].Selected then SelectItem(I,[]);
      Exit;
    end;
    if Button=mbLeft then
    begin
      Selecting:=True;
      ExtendSelection:=(ssCtrl in Shift) or (ssShift in Shift);
      DragOrigin:=Point(X,Y);
      MoveMarquee(X,Y);
      Exit;
    end;
  end;
  if Button=mbLeft then SelectItem(-1,[]);
end;

procedure TTrayWindow.TrayMouseMove(Sender: TObject; Shift: TShiftState; X,Y: Integer);
var Delta,N: Integer;
begin
  if Selecting then
  begin
    if ssLeft in Shift then
    begin
      MoveMarquee(X,Y);
      Exit;
    end;
    Selecting:=False;
    Surface.Invalidate;
  end;
  if (PressIndex>=0) and (Sender=Surface) then
  begin
    if not (ssLeft in Shift) then CancelDrag
    else
    begin
      if not ItemDrag then
        ItemDrag:=(Abs(X-PressPoint.X)>Mouse.DragThreshold) or
          (Abs(Y-PressPoint.Y)>Mouse.DragThreshold);
      if ItemDrag then
      begin
        SetHot(-1);
        DragTo(X,Y);
      end;
      Exit;
    end;
  end;
  if (DragCol<0) or not (ssLeft in Shift) then
  begin
    if Sender=Surface then
    begin
      N:=ItemAt(X,Y);
      SetHot(N);
      if (Opt.View=2) and (Y<HeaderSize) and (ColumnAt(X)>=0) then Surface.Cursor:=crHSplit
      else Surface.Cursor:=crDefault;
    end;
    Exit;
  end;
  Delta:=Mouse.CursorPos.X-DragStart;
  N:=MulDiv(DragSize+Delta,96,Max(1,Px(96)));
  Opt.Col[DragCol]:=EnsureRange(N,44,1600);
  Arrange;
end;

procedure TTrayWindow.TrayMouseUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X,Y: Integer);
var I: Integer;
begin
  if Button<>mbLeft then Exit;
  if ItemDrag then
  begin
    DragTo(X,Y);
    Drop;
    Exit;
  end;
  I:=PressIndex;
  if CollapseOnUp and (I>=0) and (I<=High(Entries)) then SelectItem(I,[]);
  CancelDrag;
  if Selecting and (Sender=Surface) then
  begin
    ExtendSelection:=ExtendSelection or (ssCtrl in Shift) or (ssShift in Shift);
    MoveMarquee(X,Y);
    FinishMarquee;
    Exit;
  end;
  if DragCol=-1 then Exit;
  DragCol:=-1;
  if Manager<>nil then Manager.Changed(False);
end;

procedure TTrayWindow.DoubleClick(Sender: TObject);
var P: TPoint;
begin
  CancelDrag;
  if Sender=Surface then
  begin
    P:=Surface.ScreenToClient(Mouse.CursorPos);
    if ItemAt(P.X,P.Y)>=0 then Command(cmdEdit);
  end;
end;

procedure TTrayWindow.FormResize(Sender: TObject);
begin
  if not InLayout and not (csDestroying in ComponentState) then Arrange;
end;

procedure TTrayWindow.AttachToDesigner(Form: TCustomForm; Page: TWinControl);
var Target: TWinControl;
    Previous: TCustomForm;
begin
  Target:=Page;
  if (Form<>nil) and (Page=nil) then
  begin
    if Float=nil then
    begin
      Float:=TForm.CreateNew(Owner);
      Float.BorderStyle:=bsNone;
      Float.ShowInTaskBar:=stNever;
      Float.PopupMode:=pmExplicit;
      Float.Position:=poDesigned;
    end;
    Target:=Float;
  end;
  if (Float<>nil) and (Target<>Float) then Float.Hide;
  if (Float<>nil) and (Target=Float) then Follow(Form)
  else Follow(nil);
  if Parent<>Target then
  begin
    ReleaseDesigner;
    Manager.DropPending:=False;
    Hide;
    ResizingTray:=False;
    Splitter.MouseCapture:=False;
    Parent:=Target;
  end;
  if Target=nil then
  begin
    if Host<>nil then ReleaseDesigner;
    Hide;
    Exit;
  end;
  if Target=Float then
  begin
    if Float.PopupParent<>Form then
    begin
      Float.Hide;
      Float.PopupParent:=Form;
    end;
  end;
  if not ResizingTray then ApplyShape;
  Show;
  if (Target=Float) and not Float.Visible then
  begin
    Previous:=Screen.ActiveCustomForm;
    Float.Show;
    if (Previous<>nil) and Previous.CanFocus then Previous.SetFocus;
  end;
end;

function TTrayWindow.Floating: Boolean;
begin
  Result:=(Float<>nil) and (Parent=Float);
end;

function TTrayWindow.Collapsed: Boolean;
begin
  Result:=Opt.Collapsed;
end;

function TTrayWindow.HasComponents: Boolean;
var D: TComponentEditorDesigner;
    I: Integer;
begin
  Result:=False;
  D:=Designer;
  if D=nil then Exit;
  for I:=0 to D.LookupRoot.ComponentCount-1 do
    if Listable(D.LookupRoot.Components[I]) then Exit(True);
end;

procedure TTrayWindow.ApplyShape;
var W,H: Integer;
begin
  if Parent=nil then Exit;
  if Vacant then
  begin
    Splitter.Hide;
    SearchBar.Hide;
    Scroll.Hide;
    NameEdit.Hide;
    Toggle.Hide;
    if Floating then
    begin
      Align:=alClient;
      PlaceFloat(0,0);
    end
    else
    begin
      Align:=alNone;
      SetBounds(0,0,0,0);
    end;
  end
  else if Collapsed then
  begin
    W:=Px(64);
    H:=Px(34);
    Splitter.Hide;
    SearchBar.Hide;
    Scroll.Hide;
    NameEdit.Hide;
    if Floating then
    begin
      Align:=alClient;
      PlaceFloat(W,H);
    end
    else
    begin
      Align:=alNone;
      SetBounds(Px(4),Parent.ClientHeight-H-Px(4),W,H);
      Anchors:=[akLeft,akBottom];
      BringToFront;
    end;
  end
  else
  begin
    if not Splitter.Visible then
    begin
      Splitter.Show;
      Splitter.Top:=0;
      Scroll.Show;
      Dirty:=True;
    end;
    if Floating then
    begin
      Align:=alClient;
      Splitter.Align:=alBottom;
    end
    else
    begin
      Align:=alBottom;
      Splitter.Align:=alTop;
    end;
    SetTrayHeight(Px(Opt.TrayHeight));
  end;
  PlaceToggle;
end;

procedure TTrayWindow.PlaceFloat(W,H: Integer);
var Form: TCustomForm;
    P: TPoint;
    R: TRect;
    Y: Integer;
begin
  Form:=Float.PopupParent;
  if Form=nil then Exit;
  P:=Form.ClientToScreen(Point(0,Form.ClientHeight));
  R:=Rect(0,0,0,0);
  GetWindowRect(Form.Handle,R);
  Y:=Min(Max(P.Y,R.Bottom),Form.Monitor.WorkareaRect.Bottom-H);
  if (Float.Left<>P.X) or (Float.Top<>Y) or (Float.Width<>W) or (Float.Height<>H) then
    Float.SetBounds(P.X,Y,W,H);
end;

procedure TTrayWindow.Follow(Form: TCustomForm);
begin
  if Form<>Followed then
  begin
    if Followed<>nil then Followed.RemoveHandlerOnChangeBounds(@FollowedMoved);
    Followed:=Form;
    if Followed<>nil then Followed.AddHandlerOnChangeBounds(@FollowedMoved);
  end;
  if Followed<>nil then Followed.FreeNotification(Self);
end;

procedure TTrayWindow.FollowedMoved(Sender: TObject);
begin
  if (csDestroying in ComponentState) or not Floating or
     (Sender<>Followed) or (Float.PopupParent<>Followed) then Exit;
  if Vacant or Collapsed then PlaceFloat(Float.Width,Float.Height)
  else SetTrayHeight(Px(Opt.TrayHeight));
end;

procedure TTrayWindow.PlaceToggle;
begin
  Toggle.Visible:=Collapsed and not Vacant;
  if not Toggle.Visible then Exit;
  Toggle.Caption:=IntToStr(Length(Entries));
  Toggle.SetBounds(0,0,ClientWidth,ClientHeight);
end;

procedure TTrayWindow.ToggleClick(Sender: TObject);
begin
  if (Sender=Toggle) or (Sender=FoldButton) then Command(cmdCollapse);
end;

procedure TTrayWindow.SetTrayHeight(AHeight: Integer);
var Lowest,Highest: Integer;
begin
  if (Parent=nil) or Vacant or Collapsed then Exit;
  Lowest:=Splitter.Height+SearchBar.Height+Px(30);
  if Floating then
  begin
    Highest:=Max(Lowest,Screen.Height*2 div 3);
    if Float.PopupParent<>nil then
      PlaceFloat(Max(Px(360),Float.PopupParent.ClientWidth),EnsureRange(AHeight,Lowest,Highest));
  end
  else Height:=EnsureRange(AHeight,Lowest,Max(Lowest,Parent.ClientHeight-Px(80)));
end;

procedure TTrayWindow.SplitterDown(Sender: TObject; Button: TMouseButton;
  Shift: TShiftState; X,Y: Integer);
begin
  if Button<>mbLeft then Exit;
  ResizeOrigin:=Splitter.ClientToScreen(Point(X,Y)).Y;
  ResizeHeight:=Height;
  ResizingTray:=True;
  Splitter.MouseCapture:=True;
end;

procedure TTrayWindow.SplitterMove(Sender: TObject; Shift: TShiftState; X,Y: Integer);
begin
  if not ResizingTray then Exit;
  if not (ssLeft in Shift) then
  begin
    ResizingTray:=False;
    Splitter.MouseCapture:=False;
    Exit;
  end;
  SetTrayHeight(ResizeHeight+IfThen(Floating,-1,1)*(ResizeOrigin-Splitter.ClientToScreen(Point(X,Y)).Y));
end;

procedure TTrayWindow.SplitterUp(Sender: TObject; Button: TMouseButton;
  Shift: TShiftState; X,Y: Integer);
begin
  if (Button<>mbLeft) or not ResizingTray then Exit;
  Opt.TrayHeight:=MulDiv(Height,96,Px(96));
  Manager.Changed(False);
  ResizingTray:=False;
  Splitter.MouseCapture:=False;
end;

procedure TTrayWindow.FitTray(Sender: TObject);
var Extent: TSize;
    H: Integer;
begin
  ResizingTray:=False;
  Splitter.MouseCapture:=False;
  RefreshItems;
  Extent:=Flow(Max(1,Scroll.Width));
  H:=Extent.cy+Splitter.Height+SearchBar.Height;
  if Extent.cx>Scroll.Width then Inc(H,GetSystemMetrics(SM_CYHSCROLL));
  SetTrayHeight(H);
  Opt.TrayHeight:=MulDiv(Height,96,Px(96));
  Manager.Changed(False);
  Layout;
end;

procedure TTrayWindow.SurfaceLeave(Sender: TObject);
begin
  if Sender=Surface then SetHot(-1);
end;

procedure TTrayWindow.SetHot(Index: Integer);
begin
  if (Index=Hot) or (Surface=nil) then Exit;
  Hot:=Index;
  if Hot>=0 then Surface.Hint:=Entries[Hot].Data[0]+' ('+Entries[Hot].Data[1]+')'
  else Surface.Hint:='';
  Application.CancelHint;
  if not (csDestroying in ComponentState) then Surface.Invalidate;
end;

procedure TTrayWindow.FocusChanged(Sender: TObject);
begin
  if (Sender=Scroll) and (Surface<>nil) and not (csDestroying in ComponentState) then
    Surface.Invalidate;
end;

procedure TTrayWindow.NameExit(Sender: TObject);
begin
  if (Sender=NameEdit) and not (csDestroying in ComponentState) then FinishRename(True);
end;

procedure TTrayWindow.Notification(AComponent: TComponent; Operation: TOperation);
begin
  if (Operation=opRemove) and (AComponent=EditingComponent) then
  begin
    EditingComponent:=nil;
    if NameEdit<>nil then NameEdit.Hide;
  end;
  if (Operation=opRemove) and (AComponent=Followed) then Followed:=nil;
  if (Operation=opRemove) and (AComponent=Host) then
  begin
    if (EditingComponent<>nil) and (EditingComponent.Owner=AComponent) then
      FinishRename(False);
    Host:=nil;
    HasOriginalIcons:=False;
    ClearItems;
    if not (csDestroying in ComponentState) then
    begin
      Arrange;
      Surface.Invalidate;
    end;
  end;
  inherited Notification(AComponent,Operation);
end;

constructor TTrayWindow.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  Caption:='';
  BevelOuter:=bvNone;
  Visible:=False;
  SetBounds(0,0,420,220);
  Splitter:=TTrayGrip.Create(Self);
  Splitter.Parent:=Self;
  Splitter.Align:=alTop;
  Splitter.Height:=Px(8);
  Splitter.BevelOuter:=bvRaised;
  Splitter.Color:=clBtnFace;
  Splitter.ParentColor:=False;
  Splitter.Cursor:=crSizeNS;
  Splitter.Hint:='Drag to resize; double-click to fit components';
  Splitter.ShowHint:=True;
  Splitter.OnMouseDown:=@SplitterDown;
  Splitter.OnMouseMove:=@SplitterMove;
  Splitter.OnMouseUp:=@SplitterUp;
  Splitter.OnDblClick:=@FitTray;
  DoubleBuffered:=True;
  Hot:=-1;
  FocusIndex:=-1;
  RevealIndex:=-1;
  DragCol:=-1;
  PressIndex:=-1;
  DropAt:=-1;
  Dirty:=True;
  TrayMenu:=TPopupMenu.Create(Self);
  TrayMenu.OnPopup:=@BuildMenu;
  SearchBar:=TPanel.Create(Self);
  SearchBar.Parent:=Self;
  SearchBar.Top:=Splitter.Height;
  SearchBar.Align:=alTop;
  SearchBar.BevelOuter:=bvNone;
  SearchBar.Caption:='';
  SearchBar.Color:=clWindow;
  SearchBar.ParentColor:=False;
  SearchBar.PopupMenu:=TrayMenu;
  SearchBar.OnMouseDown:=@PaneMouseDown;
  Toggle:=TSpeedButton.Create(Self);
  Toggle.Parent:=Self;
  Toggle.ShowHint:=True;
  Toggle.PopupMenu:=TrayMenu;
  Toggle.OnClick:=@ToggleClick;
  Toggle.Images:=IDEImages.Images_24;
  Toggle.ImageIndex:=IDEImages.GetImageIndex('default',24);
  Toggle.Hint:='Show components';
  Toggle.Visible:=False;
  MenuButton:=TSpeedButton.Create(Self);
  MenuButton.Parent:=SearchBar;
  MenuButton.Flat:=True;
  MenuButton.Images:=IDEImages.Images_16;
  MenuButton.ImageIndex:=IDEImages.GetImageIndex('menu_environment_options',16);
  MenuButton.Caption:='Options';
  MenuButton.Hint:='Tray options';
  MenuButton.ShowHint:=True;
  MenuButton.OnClick:=@MenuButtonClick;
  FoldButton:=TSpeedButton.Create(Self);
  FoldButton.Parent:=SearchBar;
  FoldButton.Flat:=True;
  FoldButton.Caption:=#$E2#$96#$BC' Collapse';
  FoldButton.Hint:='Collapse to icon';
  FoldButton.ShowHint:=True;
  FoldButton.OnClick:=@ToggleClick;
  SearchEdit:=TTraySearch.Create(Self);
  SearchEdit.Parent:=SearchBar;
  SearchEdit.CharCase:=ecNormal;
  SearchEdit.FocusOnButtonClick:=True;
  SearchEdit.ButtonHint:='Clear search';
  SearchEdit.ShowHint:=True;
  SearchEdit.TextHint:='Search components';
  SearchEdit.OnChange:=@SearchChanged;
  LeftGrip:=NewGrip;
  RightGrip:=NewGrip;
  Scroll:=TTrayScroll.Create(Self);
  Scroll.Parent:=Self;
  Scroll.Align:=alClient;
  Scroll.DoubleBuffered:=True;
  Scroll.VertScrollBar.Tracking:=True;
  Scroll.HorzScrollBar.Tracking:=True;
  Scroll.BorderStyle:=bsNone;
  Scroll.TabStop:=True;
  Scroll.Color:=clWindow;
  Scroll.PopupMenu:=TrayMenu;
  Scroll.OnEnter:=@FocusChanged;
  Scroll.OnExit:=@FocusChanged;
  Scroll.OnMouseDown:=@TrayMouseDown;
  Scroll.OnUTF8KeyPress:=@TypeToSearch;
  Surface:=TPaintBox.Create(Self);
  Surface.Parent:=Scroll;
  Surface.OnMouseDown:=@TrayMouseDown;
  Surface.OnMouseUp:=@TrayMouseUp;
  Surface.OnMouseMove:=@TrayMouseMove;
  Surface.OnDblClick:=@DoubleClick;
  Surface.OnPaint:=@DrawSurface;
  Surface.OnMouseLeave:=@SurfaceLeave;
  Surface.ShowHint:=True;
  Surface.PopupMenu:=TrayMenu;
  NameEdit:=TEdit.Create(Self);
  NameEdit.Visible:=False;
  NameEdit.Parent:=Self;
  NameEdit.OnExit:=@NameExit;
  OnResize:=@FormResize;
  HeaderSize:=Px(24);
  Arrange;
  TrayWindow:=Self;
end;

destructor TTrayWindow.Destroy;
begin
  Follow(nil);
  if Manager<>nil then
  begin
    if Manager.FilterHost=Self then Manager.FilterHost:=nil;
  end;
  ReleaseDesigner;
  if NameEdit<>nil then NameEdit.OnExit:=nil;
  if SearchEdit<>nil then SearchEdit.OnChange:=nil;
  if Scroll<>nil then
  begin
    Scroll.OnEnter:=nil;
    Scroll.OnExit:=nil;
  end;
  if TrayMenu<>nil then TrayMenu.OnPopup:=nil;
  Editor.Free;
  if TrayWindow=Self then TrayWindow:=nil;
  inherited Destroy;
end;

procedure TTrayWindow.ReleaseDesigner;
var D: TComponentEditorDesigner;
begin
  if EditingComponent<>nil then FinishRename(False);
  if Manager<>nil then
    if Manager.FilterHost=Self then
    begin
      Manager.FilterHost:=nil;
      Manager.WantFilter:=False;
    end;
  if Host<>nil then
  begin
    if HasOriginalIcons and not Application.Terminated and
       not (csDestroying in Host.ComponentState) and
       (Host.Designer is TComponentEditorDesigner) then
    begin
      D:=TComponentEditorDesigner(Host.Designer);
      HasOriginalIcons:=False;
      D.ShowNonVisualComponents:=OriginalIcons;
      Host.Invalidate;
    end;
    if Host<>Followed then Host.RemoveFreeNotification(Self);
  end;
  Host:=nil;
  HasOriginalIcons:=False;
  ClearItems;
end;

procedure TTrayWindow.ClearItems;
begin
  SetLength(Entries,0);
  SetLength(Members,0);
  CancelDrag;
  AnchorComponent:=nil;
  DragCol:=-1;
  FreeAndNil(Editor);
  Dirty:=False;
  Selecting:=False;
  ItemMenu:=False;
  SetHot(-1);
  FocusIndex:=-1;
  RevealIndex:=-1;
  Marquee:=Rect(0,0,0,0);
end;

function TTrayWindow.Designer: TComponentEditorDesigner;
begin
  Result:=nil;
  if (Host<>nil) and not (csDestroying in Host.ComponentState) and
     (Host.Designer is TComponentEditorDesigner) then
    Result:=TComponentEditorDesigner(Host.Designer);
end;

function TTrayWindow.Px(N: Integer): Integer;
begin
  Result:=MulDiv(N,Font.PixelsPerInch,96);
end;

function TTrayWindow.TrayShowing: Boolean;
var C: TControl;
    Form: TCustomForm;
    Page: TWinControl;
begin
  Result:=False;
  if csDestroying in ComponentState then Exit;
  C:=Self;
  while C<>nil do
  begin
    if not C.Visible then Exit;
    if (C is TCustomForm) and
       (TCustomForm(C).WindowState=wsMinimized) then Exit;
    C:=C.Parent;
  end;
  if not Showing or (Parent=nil) then Exit;
  Form:=ActiveTarget(Page);
  if Form=nil then Exit;
  if Page<>nil then Result:=Page=Parent
  else Result:=Floating and (Float.PopupParent=Form);
end;

procedure TTrayWindow.Sync;
var D: TComponentEditorDesigner;
    S: TPersistentSelectionList;
    Reshape,Empty: Boolean;
begin
  if not TrayShowing then
  begin
    if (Host<>nil) or HasOriginalIcons or (Length(Entries)>0) then
    begin
      ReleaseDesigner;
      Arrange;
    end;
    Exit;
  end;
  D:=ActiveDesigner;
  if D=nil then
  begin
    if (Host<>nil) or HasOriginalIcons or (Length(Entries)>0) then
    begin
      ReleaseDesigner;
      Arrange;
    end;
    Exit;
  end;
  Reshape:=False;
  if (Host<>D.Form) or not HasOriginalIcons then
  begin
    ReleaseDesigner;
    Host:=D.Form;
    if Host<>nil then Host.FreeNotification(Self);
    OriginalIcons:=D.ShowNonVisualComponents;
    HasOriginalIcons:=True;
    Dirty:=True;
    if SearchForm<>Pointer(D.Form) then
    begin
      SearchForm:=Pointer(D.Form);
      SearchEdit.Text:='';
      if Opt.StartCollapsed then Opt.Collapsed:=True;
      Reshape:=True;
    end;
  end;
  Empty:=not HasComponents;
  if Reshape or (Empty<>Vacant) then
  begin
    Vacant:=Empty;
    ApplyShape;
    LastWidth:=-1;
  end;
  if D.ShowNonVisualComponents<>Opt.Icons then
  begin
    S:=TPersistentSelectionList.Create;
    try
      GlobalDesignHook.GetSelection(S);
      D.ShowNonVisualComponents:=Opt.Icons;
      if not Opt.Icons and (S.Count>0) then
      begin
        S.ForceUpdate:=True;
        SetDesignerSelection(S);
      end;
    finally
      S.Free;
    end;
  end;
  RefreshItems;
  if Collapsed then PlaceToggle;
  if (LastWidth<>ClientWidth) or (LastHeight<>ClientHeight) or
     (LastPPI<>Px(96)) then Arrange;
  if RevealIndex>=0 then
  begin
    Reveal(RevealIndex);
    RevealIndex:=-1;
  end;
end;

procedure TTrayWindow.Arrange;
var
  W,I: Integer;
  Measure: TBitmap;
begin
  if InLayout or (csDestroying in ComponentState) or
     (Scroll=nil) or (Surface=nil) then Exit;
  if Vacant then Exit;
  if Collapsed then
  begin
    PlaceToggle;
    Exit;
  end;
  LayoutSearch;
  PlaceToggle;
  InLayout:=True;
  DisableAlign;
  try
    Measure:=TBitmap.Create;
    try
      Measure.SetSize(1,1);
      Measure.Canvas.Font.Assign(Font);
      Measure.Canvas.Font.PixelsPerInch:=Px(96);
      W:=Measure.Canvas.TextHeight('Ag');
      HeaderSize:=Max(Px(24),W+Px(8));
      IconSize:=Px(IfThen(Opt.View=0,24,16));
      RowSize:=Max(W,IconSize)+Px(8);
      for I:=0 to High(Entries) do
        Entries[I].LabelWidth:=Measure.Canvas.TextWidth(Entries[I].Data[0]);
    finally
      Measure.Free;
    end;
    Layout;
    Surface.Invalidate;
    LastWidth:=ClientWidth;
    LastHeight:=ClientHeight;
    LastPPI:=Px(96);
  finally
    try
      EnableAlign;
    finally
      InLayout:=False;
    end;
  end;
end;

function TTrayWindow.MembersChanged(Root: TComponent): Boolean;
var I: Integer;
    C: TComponent;
begin
  if Dirty or (Root.ComponentCount<>Length(Members)) then Exit(True);
  for I:=0 to High(Members) do
  begin
    C:=Root.Components[I];
    if (Members[I].Instance<>C) or (Members[I].ComponentName<>C.Name) then Exit(True);
  end;
  Result:=False;
end;

procedure TTrayWindow.RebuildEntries(Root: TComponent);
var C: TComponent;
    I,N: Integer;
    FocusedItem: TComponent;
    R: TRegisteredComponent;
    P: TIDEPackage;
    E: TEntry;
begin
  FocusedItem:=nil;
  if (FocusIndex>=0) and (FocusIndex<Length(Entries)) then
    FocusedItem:=Entries[FocusIndex].Comp;
  SetLength(Members,Root.ComponentCount);
  Dirty:=False;
  SetLength(Entries,Root.ComponentCount);
  N:=0;
  for I:=0 to Root.ComponentCount-1 do
  begin
    C:=Root.Components[I];
    Members[I].Instance:=C;
    Members[I].ComponentName:=C.Name;
    if not Listable(C) then Continue;
    R:=IDEComponentPalette.FindRegComponent(C.ClassType);
    E:=Default(TEntry);
    E.Comp:=C;
    E.Ordinal:=I;
    E.Data[0]:=C.Name;
    E.Data[1]:=C.ClassName;
    if not Matches(E,SearchEdit.Text) then Continue;
    if R<>nil then E.Data[2]:=R.OrigPageName
    else E.Data[2]:='(unregistered)';
    E.Data[3]:='(unknown)';
    E.Data[4]:=C.UnitName;
    if ((Opt.View=2) or (Opt.Group=3)) and (PackageEditingInterface<>nil) then
    begin
      P:=PackageEditingInterface.FindInstalledPackageWithUnit(E.Data[4]);
      if P<>nil then E.Data[3]:=P.Name;
    end;
    E.Glyph24:=IDEImages.GetImageIndex(E.Data[4]+'.'+E.Data[1],24);
    if E.Glyph24<0 then E.Glyph24:=IDEImages.GetImageIndex(E.Data[1],24);
    if E.Glyph24<0 then E.Glyph24:=IDEImages.GetImageIndex('default',24);
    E.Glyph16:=IDEImages.GetImageIndex(E.Data[4]+'.'+E.Data[1],16);
    if E.Glyph16<0 then E.Glyph16:=IDEImages.GetImageIndex(E.Data[1],16);
    if E.Glyph16<0 then E.Glyph16:=IDEImages.GetImageIndex('default',16);
    Entries[N]:=E;
    Inc(N);
  end;
  SetLength(Entries,N);
  SortEntries(Entries,Opt.Group,Opt.Sort);
  CancelDrag;
  Selecting:=False;
  SetHot(-1);
  FocusIndex:=IndexOfComponent(Entries,FocusedItem);
  if IndexOfComponent(Entries,AnchorComponent)<0 then AnchorComponent:=nil;
  RevealIndex:=-1;
  Arrange;
end;

procedure TTrayWindow.SyncSelection;
var I: Integer;
    S: TPersistentSelectionList;
    NeedsRepaint: Boolean;
begin
  if GlobalDesignHook=nil then Exit;
  NeedsRepaint:=False;
  S:=TPersistentSelectionList.Create;
  try
    GlobalDesignHook.GetSelection(S);
    for I:=0 to High(Entries) do
      if Entries[I].Selected<>(S.IndexOf(Entries[I].Comp)>=0) then
      begin
        Entries[I].Selected:=not Entries[I].Selected;
        if Entries[I].Selected and (S.Count=1) then
        begin
          FocusIndex:=I;
          AnchorComponent:=Entries[I].Comp;
          RevealIndex:=I;
        end;
        NeedsRepaint:=True;
      end;
  finally
    S.Free;
  end;
  if NeedsRepaint then Surface.Invalidate;
end;


procedure TTrayWindow.RefreshItems;
var D: TComponentEditorDesigner;
begin
  D:=Designer;
  if D=nil then
  begin
    if (Length(Entries)>0) or (Length(Members)>0) then
    begin
      ClearItems;
      Arrange;
    end;
    Exit;
  end;
  if MembersChanged(D.LookupRoot) then RebuildEntries(D.LookupRoot);
  SyncSelection;
end;

function TTrayWindow.Flow(Span: Integer): TSize;
var I,J,X,Y,W,Gap,Pad,Limit: Integer;
begin
  Gap:=Px(4);
  Pad:=Px(6);
  Result.cx:=Span;
  X:=Pad;
  Y:=Pad;
  W:=0;
  if Opt.View=2 then
  begin
    for J:=0 to High(Opt.Col) do Inc(W,Px(Opt.Col[J]));
    Result.cx:=Max(Span,W);
    Pad:=0;
    Gap:=0;
    X:=0;
    Y:=HeaderSize;
  end;
  Limit:=Max(1,Span-2*Pad);
  for I:=0 to High(Entries) do
  begin
    Entries[I].GroupSize:=0;
    if (Opt.Group>0) and ((I=0) or
       (Entries[I-1].Data[Opt.Group]<>Entries[I].Data[Opt.Group])) then
    begin
      if X>Pad then Inc(Y,RowSize+Gap);
      X:=Pad;
      Inc(Y,HeaderSize);
      J:=I+1;
      while (J<Length(Entries)) and
        (Entries[J].Data[Opt.Group]=Entries[I].Data[Opt.Group]) do Inc(J);
      Entries[I].GroupSize:=J-I;
    end;
    if Opt.View<>2 then
      W:=Min(Limit,Entries[I].LabelWidth+IconSize+Px(24));
    if (X>Pad) and ((Opt.View=2) or (X+W>Span-Pad)) then
    begin
      X:=Pad;
      Inc(Y,RowSize+Gap);
    end;
    Entries[I].Box:=Rect(X,Y,X+W,Y+RowSize);
    Inc(X,W+Gap);
  end;
  Result.cy:=Y+RowSize+Pad;
end;

procedure TTrayWindow.Layout;
var Extent: TSize;
    W,H,OldX,OldY: Integer;
begin
  OldX:=Scroll.HorzScrollBar.Position;
  OldY:=Scroll.VertScrollBar.Position;
  W:=Max(1,Scroll.Width);
  H:=Scroll.Height;
  Extent:=Flow(W);
  if Extent.cx>W then Dec(H,GetSystemMetrics(SM_CYHSCROLL));
  if Extent.cy>H then
    Extent:=Flow(Max(1,Scroll.VertScrollBar.ClientSizeWithBar));
  Scroll.VertScrollBar.Increment:=Max(1,RowSize);
  Surface.SetBounds(-Scroll.HorzScrollBar.Position,-Scroll.VertScrollBar.Position,
    Extent.cx,Max(Extent.cy,H));
  Scroll.HorzScrollBar.Position:=OldX;
  Scroll.VertScrollBar.Position:=OldY;
  Surface.Invalidate;
end;

procedure TTrayWindow.Reveal(Index: Integer);
var B: TRect;
begin
  if (Index<0) or (Index>High(Entries)) or not Scroll.Showing then Exit;
  B:=Entries[Index].Box;
  with Scroll.VertScrollBar do
    if B.Top<Position then Position:=Max(0,B.Top-Px(4))
    else if B.Bottom>Position+Scroll.ClientHeight then
      Position:=B.Bottom-Scroll.ClientHeight+Px(4);
end;

function TTrayWindow.ItemAt(X,Y: Integer): Integer;
var I: Integer;
begin
  for I:=0 to High(Entries) do
    if PtInRect(Entries[I].Box,Point(X,Y)) then Exit(I);
  Result:=-1;
end;

procedure TTrayWindow.Navigate(Key: Word; Shift: TShiftState);
var I,Target: Integer;
begin
  RefreshItems;
  if Length(Entries)=0 then Exit;
  I:=FocusIndex;
  Target:=I;
  if (I<0) or (I>High(Entries)) then Target:=IfThen(Key=VK_END,High(Entries),0)
  else case Key of
    VK_HOME: Target:=0;
    VK_END: Target:=High(Entries);
    VK_LEFT: Target:=Max(0,I-1);
    VK_RIGHT: Target:=Min(High(Entries),I+1);
    VK_UP,VK_DOWN: Target:=NextRow(Entries,I,Key=VK_DOWN);
  end;
  SelectItem(Target,Shift);
  Reveal(Target);
end;

function TTrayWindow.ColumnAt(X: Integer): Integer;
var I,N: Integer;
begin
  N:=0;
  for I:=0 to 4 do
  begin
    Inc(N,Px(Opt.Col[I]));
    if Abs(N-X)<=Px(4) then Exit(I);
  end;
  Result:=-1;
end;

procedure TTrayWindow.SelectItem(Index: Integer; Shift: TShiftState);
var S: TPersistentSelectionList;
    I,A: Integer;
    D: TComponentEditorDesigner;
begin
  D:=Designer;
  if D=nil then Exit;
  S:=TPersistentSelectionList.Create;
  try
    if (ssCtrl in Shift) and (GlobalDesignHook.LookupRoot=D.LookupRoot) then
      for I:=0 to High(Entries) do
        if Entries[I].Selected then S.Add(Entries[I].Comp);
    if Index=-2 then
    begin
      for I:=0 to High(Entries) do S.Add(Entries[I].Comp);
    end
    else if Index>=0 then
    begin
      A:=Index;
      if ssShift in Shift then
      begin
        for I:=0 to High(Entries) do
          if Entries[I].Comp=AnchorComponent then A:=I;
      end
      else AnchorComponent:=Entries[Index].Comp;
      for I:=Min(A,Index) to Max(A,Index) do
        if S.IndexOf(Entries[I].Comp)<0 then S.Add(Entries[I].Comp)
        else if not (ssShift in Shift) then S.Remove(Entries[I].Comp);
    end;
    if S.Count=0 then S.Add(D.LookupRoot);
    SetDesignerSelection(S);
  finally
    S.Free;
  end;
  if Designer<>nil then
  begin
    RefreshItems;
    if Index>=0 then FocusIndex:=Index;
    if Index=-1 then FocusIndex:=-1;
    if Index=-2 then FocusIndex:=0;
    Surface.Invalidate;
  end;
end;

procedure TTrayWindow.FocusAdded(C: TComponent);
var I: Integer;
begin
  if (IndexOfComponent(Entries,C)<0) and (SearchEdit.Text<>'') then
  begin
    SearchEdit.Text:='';
    RefreshItems;
  end;
  for I:=0 to High(Entries) do
    if Entries[I].Comp=C then
    begin
      if Manager.SinglePlacement or not Entries[I].Selected then SelectItem(I,[]);
      FocusIndex:=I;
      AnchorComponent:=C;
      Scroll.HorzScrollBar.Position:=0;
      Reveal(I);
      if Scroll.CanFocus then Scroll.SetFocus;
      Surface.Invalidate;
      Exit;
    end;
end;

procedure TTrayWindow.InsertPalette;
var R: TRegisteredComponent;
    K: TComponentClass;
    D: TComponentEditorDesigner;
    X,Y: Integer;
begin
  D:=Designer;
  R:=IDEComponentPalette.Selected;
  if (D=nil) or (D<>ActiveDesigner) or not Eligible(R) or not R.CanBeCreatedInDesigner then Exit;
  K:=R.GetCreationClass;
  if (K=nil) or K.InheritsFrom(TControl) then Exit;
  if Manager<>nil then
  begin
    Manager.FilterHost:=Self;
    Manager.WantFilter:=Opt.Filter;
  end;
  if GlobalDesignHook.LookupRoot<>D.LookupRoot then SelectItem(-1,[]);
  if not FormEditingHook.GetDefaultComponentPosition(K,D.LookupRoot,X,Y) then Exit;
  D.AddComponent(R,K,D.LookupRoot,X,Y,0,0);
  Dirty:=True;
end;

function TTrayWindow.Current: TComponent;
var I: Integer;
begin
  Result:=nil;
  for I:=0 to High(Entries) do
    if Entries[I].Selected then Exit(Entries[I].Comp);
end;

procedure TTrayWindow.BeginRename(C: TComponent);
var I,X,Y,W: Integer;
    B: TRect;
begin
  if (C=nil) or not Scroll.Showing then Exit;
  I:=0;
  while (I<Length(Entries)) and (Entries[I].Comp<>C) do Inc(I);
  if I>=Length(Entries) then Exit;
  Reveal(I);
  Scroll.HorzScrollBar.Position:=0;
  B:=Entries[I].Box;
  W:=Min(Max(Px(108),Entries[I].LabelWidth+Px(32)),Max(1,Scroll.ClientWidth-Px(8)));
  X:=Min(B.Left+IconSize+Px(10),Scroll.ClientWidth-W-Px(3));
  Y:=B.Top-Scroll.VertScrollBar.Position+(RowSize-NameEdit.Height) div 2;
  EditingName:=C.Name;
  EditingComponent:=C;
  C.FreeNotification(Self);
  NameEdit.Text:=EditingName;
  NameEdit.SetBounds(Scroll.Left+Max(0,X),Scroll.Top+Max(0,Y),W,NameEdit.Height);
  NameEdit.Show;
  NameEdit.BringToFront;
  NameEdit.SetFocus;
  NameEdit.SelectAll;
end;

procedure TTrayWindow.FinishRename(Commit: Boolean);
var C: TComponent;
    Prop: TComponentNamePropertyEditor;
    NewName: string;
    D: TComponentEditorDesigner;
begin
  C:=EditingComponent;
  if C=nil then Exit;
  EditingComponent:=nil;
  C.RemoveFreeNotification(Self);
  NewName:=Trim(NameEdit.Text);
  NameEdit.Hide;
  D:=Designer;
  if not Commit or (D=nil) or (D<>ActiveDesigner) or (NewName=EditingName) or
     (D.LookupRoot.FindComponent(EditingName)<>C) then Exit;
  Prop:=TComponentNamePropertyEditor.Create(D.PropertyEditorHook,1);
  try
    Prop.SetPropEntry(0,C,GetPropInfo(C,'Name'));
    Prop.Initialize;
    Prop.SetValue(NewName);
  finally
    Prop.Free;
  end;
  Dirty:=True;
  RefreshItems;
end;

procedure TTrayWindow.Command(ID: Integer);
var C: TComponent;
    D: TComponentEditorDesigner;
    S: TPersistentSelectionList;
    I,J: Integer;
    Rebuild: Boolean;
begin
  D:=Designer;
  if (D<>nil) and (D<>ActiveDesigner) then Exit;
  if (D=nil) and (ID<cmdIcons) then Exit;
  if (D=nil) and (ID>=cmdVerb) then Exit;
  RefreshItems;
  C:=Current;
  if ID>=cmdVerb then
  begin
    if (Editor<>nil) and (C<>nil) and (Editor.GetComponent=C) then
      Editor.ExecuteVerb(ID-cmdVerb);
    Exit;
  end;
  if ID in [cmdDelete,cmdCopy,cmdCut] then
  begin
    if C=nil then Exit;
    S:=TPersistentSelectionList.Create;
    try
      GlobalDesignHook.GetSelection(S);
      for I:=0 to S.Count-1 do
      begin
        J:=0;
        while (J<Length(Entries)) and (Entries[J].Comp<>S[I]) do Inc(J);
        if J=Length(Entries) then Exit;
      end;
    finally
      S.Free;
    end;
  end;
  Rebuild:=False;
  case ID of
    cmdEdit: if C<>nil then D.InvokeComponentEditor(C);
    cmdRename: BeginRename(C);
    cmdDelete: D.DeleteSelection;
    cmdCopy: if D.CanCopy then D.CopySelection;
    cmdCut: if D.CanCopy then D.CutSelection;
    cmdPaste:
      begin
        if C=nil then SelectItem(-1,[]);
        if D.CanPaste then D.PasteSelection([cpsfFindUniquePositions]);
      end;
    cmdAll: SelectItem(-2,[]);
    cmdIcons: Opt.Icons:=not Opt.Icons;
    cmdFilter:
      begin
        Opt.Filter:=not Opt.Filter;
        if Manager<>nil then
        begin
          Manager.FilterHost:=Self;
          Manager.WantFilter:=Opt.Filter;
        end;
      end;
    cmdSearchLeft, cmdSearchRight:
      begin
        Opt.SearchRight:=ID=cmdSearchRight;
        Opt.SearchOffset:=0;
        if Opt.SearchWidth=0 then Opt.SearchWidth:=SearchCompact;
      end;
    cmdLockSort: Opt.LockSort:=not Opt.LockSort;
    cmdCollapse:
      begin
        Opt.Collapsed:=not Opt.Collapsed;
        if EditingComponent<>nil then FinishRename(False);
        CancelDrag;
        SearchEdit.Text:='';
        ApplyShape;
      end;
    cmdStartCollapsed: Opt.StartCollapsed:=not Opt.StartCollapsed;
    cmdShowSearch:
      begin
        Opt.ShowSearch:=not Opt.ShowSearch;
        if not Opt.ShowSearch then
        begin
          SearchEdit.Text:='';
          if Scroll.CanFocus then Scroll.SetFocus;
        end;
      end;
    cmdSearchWide:
      begin
        Opt.SearchWidth:=IfThen(Opt.SearchWidth=0,SearchCompact,0);
        Opt.SearchOffset:=0;
      end;
    cmdView..cmdView+2:
      begin
        Opt.View:=ID-cmdView;
        Rebuild:=True;
      end;
    cmdGroup..cmdGroup+3:
      begin
        Opt.Group:=ID-cmdGroup;
        Rebuild:=True;
      end;
    cmdSort..cmdSort+3:
      begin
        Opt.Sort:=ID-cmdSort;
        Rebuild:=True;
      end;
  end;
  if ID>=cmdIcons then
  begin
    if Manager<>nil then Manager.Changed(Rebuild);
    if (ID=cmdSearchLeft) or (ID=cmdSearchRight) or (ID=cmdSearchWide) or (ID=cmdShowSearch) or (ID=cmdCollapse) then Arrange;
    if ID=cmdIcons then
    begin
      Sync;
      Surface.Invalidate;
    end
    else if Rebuild then
    begin
      if D=nil then Arrange else Sync;
    end;
  end;
end;

procedure TTrayWindow.MenuClick(Sender: TObject);
begin
  Command(TMenuItem(Sender).Tag);
end;

procedure TTrayWindow.ShowKeyboardMenu;
var P: TPoint;
    I: Integer;
begin
  RefreshItems;
  I:=FocusIndex;
  ItemMenu:=(I>=0) and (I<Length(Entries)) and Entries[I].Selected and Scroll.Showing;
  if ItemMenu then
  begin
    Reveal(I);
    P:=Surface.ClientToScreen(Point(Entries[I].Box.Left+Px(8),Entries[I].Box.Bottom));
  end
  else P:=Scroll.ClientToScreen(Point(Px(8),Px(8)));
  TrayMenu.PopUp(P.X,P.Y);
end;

procedure TTrayWindow.BuildMenu(Sender: TObject);
var Root,Options,M,Sub: TMenuItem;
    C: TComponent;
    I,Count: Integer;
    S: TPersistentSelectionList;
    D: TComponentEditorDesigner;
    CanEdit,CanChange: Boolean;
  function Add(ParentItem: TMenuItem; const Caption: string; ID: Integer;
    Key: TShortCut=0; Enabled: Boolean=True): TMenuItem;
  begin
    Result:=TMenuItem.Create(TrayMenu);
    Result.Caption:=Caption;
    Result.Tag:=ID;
    Result.ShortCut:=Key;
    Result.Enabled:=Enabled;
    if ID>0 then Result.OnClick:=@MenuClick;
    ParentItem.Add(Result);
  end;
  function Choices(const Caption: string; Base,Value: Integer; const Titles: array of string): TMenuItem;
  var Choice: TMenuItem;
      K: Integer;
  begin
    Result:=Add(Options,Caption,0);
    for K:=0 to High(Titles) do
    begin
      Choice:=Add(Result,Titles[K],Base+K);
      Choice.RadioItem:=True;
      Choice.Checked:=K=Value;
    end;
  end;

  procedure SearchChoice(const Caption: string; ID: Integer; Selected: Boolean);
  var Choice: TMenuItem;
  begin
    Choice:=Add(Sub,Caption,ID,0,Opt.ShowSearch);
    Choice.RadioItem:=True;
    Choice.Checked:=Selected;
  end;
begin
  Root:=TPopupMenu(Sender).Items;
  Root.Clear;
  FreeAndNil(Editor);
  D:=Designer;
  Options:=Root;
  if D<>nil then
  begin
    RefreshItems;
    C:=Current;
    Count:=0;
    for I:=0 to High(Entries) do
      if Entries[I].Selected then Inc(Count);
    S:=TPersistentSelectionList.Create;
    try
      GlobalDesignHook.GetSelection(S);
      CanChange:=ItemMenu and (C<>nil) and (Count=S.Count);
      CanEdit:=CanChange and (Count=1);
    finally
      S.Free;
    end;

    if CanEdit then
    begin
      Editor:=ComponentEditors.GetComponentEditor(C,D);
      if Editor<>nil then
        for I:=0 to Editor.GetVerbCount-1 do
        begin
          M:=Add(Root,Editor.GetVerb(I),cmdVerb+I);
          Editor.PrepareItem(I,M);
        end;
      if Root.Count=0 then Add(Root,'Edit',cmdEdit,ShortCut(VK_RETURN,[]));
      if (Root.Count=1) and (Editor is TDefaultComponentEditor) then
        Root.Items[0].Default:=True;
      Add(Root,'Rename...',cmdRename,ShortCut(VK_F2,[]));
      Add(Root,'-',0);
    end;

    if CanChange then
    begin
      Add(Root,'Cut',cmdCut,ShortCut(VK_X,[ssCtrl]),D.CanCopy);
      Add(Root,'Copy',cmdCopy,ShortCut(VK_C,[ssCtrl]),D.CanCopy);
    end;
    Add(Root,'Paste',cmdPaste,ShortCut(VK_V,[ssCtrl]),D.CanPaste);
    if CanChange then Add(Root,'Delete',cmdDelete,ShortCut(VK_DELETE,[]));
    Add(Root,'Select All',cmdAll,ShortCut(VK_A,[ssCtrl]),Length(Entries)>0);
    Add(Root,'-',0);

    if CanChange then Options:=Add(Root,'Component Tray',0);
  end;
  Choices('View',cmdView,Opt.View,['Icons','Small Icons','Details']);
  Sub:=Choices('Sort by',cmdSort,Opt.Sort,['Creation Order','Name','Type','Type and Name']);
  Add(Sub,'-',0);
  Add(Sub,'Lock Sort Order',cmdLockSort).Checked:=Opt.LockSort;
  Choices('Group by',cmdGroup,Opt.Group,['None','Type','Category','Package']);
  Add(Options,'-',0);
  Sub:=Add(Options,'Search Box',0);
  Add(Sub,'Show',cmdShowSearch).Checked:=Opt.ShowSearch;
  Add(Sub,'-',0);
  SearchChoice('Left',cmdSearchLeft,(Opt.SearchWidth<>0) and not Opt.SearchRight);
  SearchChoice('Right',cmdSearchRight,(Opt.SearchWidth<>0) and Opt.SearchRight);
  SearchChoice('Full Width',cmdSearchWide,Opt.SearchWidth=0);
  Add(Options,'Show Icons on Form',cmdIcons,ShortCut(VK_H,[ssCtrl])).Checked:=Opt.Icons;
  Add(Options,'Filter Component Palette',cmdFilter).Checked:=Opt.Filter;
  Add(Options,'-',0);
  Add(Options,'Collapse by Default',cmdStartCollapsed).Checked:=Opt.StartCollapsed;
end;

procedure ShowTrayWindow(Sender: TObject);
begin
  if Manager=nil then Exit;
  Opt.Enabled:=not Opt.Enabled;
  Manager.Changed(False);
  Manager.Tick(Manager.Timer);
end;

procedure Register;
var Cat: TIDECommandCategory;
    Cmd: TIDECommand;
begin
  if Manager=nil then Manager:=TManager.Create(Application);
  Cat:=IDECommandList.FindCategoryByName(CommandCategoryViewName);
  if Cat=nil then
    raise Exception.Create('ComponentTray: command category '+CommandCategoryViewName+' not found');
  Cmd:=RegisterIDECommand(Cat,'ViewComponentTray','Component Tray',
    CleanIDEShortCut,CleanIDEShortCut,nil,@ShowTrayWindow);
  RegisterIDEMenuCommand(itmViewMainWindows,'ViewComponentTray','Component Tray',
    nil,nil,Cmd,'menu_view_components');

end;

finalization
  FreeAndNil(Manager);
end.
