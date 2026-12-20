{ Copyright (c) 2026 Senecovian <senecovian@gmail.com> }
{ LGPL-2.1-or-later with the linking exception in LICENSE }

unit ComponentTrayReg;

{$mode objfpc}{$H+}

interface

procedure Register;

implementation

uses
  Classes, SysUtils, Types, Math, TypInfo, Forms, Controls, Graphics, ExtCtrls,
  Menus, MenuIntf, StdCtrls, Buttons, LCLType, LMessages, LCLIntf, ActnList,
  ComponentReg, ComponentEditors, FormEditingIntf, PropEdits, IDEImagesIntf,
  PackageIntf, BaseIDEIntf, LazConfigStorage, IDEWindowIntf, IDECommands,
  LazIDEIntf;

const
  ConfigFile = 'lazcomponenttray.xml';
  TrayWindowName = 'ComponentTrayWindow';
  Columns: array[0..4] of string = ('Name','Type','Category','Package','Unit');
  cmdEdit=1; cmdRename=2; cmdDelete=3; cmdCut=4; cmdCopy=5; cmdPaste=6;
  cmdAll=7; cmdIcons=8; cmdCollapse=9; cmdFilter=10;
  cmdView=20; cmdGroup=30; cmdSort=50; cmdVerb=100;

type
  TOptions = record
    View, Group, Sort: Integer;
    Col: array[0..4] of Integer;
    Collapsed, Icons, Filter, OpenedOnce: Boolean;
  end;

  TEntry = record
    Comp: TComponent;
    Data: array[0..4] of string;
    Glyph16, Glyph24, Ordinal, GroupSize, LabelWidth: Integer;
    Selected: Boolean;
    Box: TRect;
  end;

  TTrayVisibility = class(TIDEComponentsMaster)
  public
    Previous: TIDEComponentsMaster;
    function DrawNonVisualComponents(ALookupRoot: TComponent): Boolean; override;
  end;

  TTrayWindow = class(TForm)
  private
    Host: TCustomForm;
    Header: TPanel;
    HeaderTitle: TLabel;
    CollapseButton, EyeButton: TSpeedButton;
    Surface: TPaintBox;
    Scroll: TScrollBox;
    NameEdit: TEdit;
    EditingName, AnchorName, CollapseIcon: string;
    EditingComponent: TComponent;
    TrayMenu: TPopupMenu;
    Editor: TBaseComponentEditor;
    Entries: array of TEntry;
    Members: array of record
      Instance: TComponent;
      ComponentName: string;
    end;
    DragCol, DragStart, DragSize, LastWidth, LastHeight, LastPPI: Integer;
    Hot, FocusIndex, RevealIndex, HeaderSize, RowSize, IconSize: Integer;
    InLayout, ItemMenu, Dirty, Selecting, ExtendSelection, AutoExpanded: Boolean;
    EyeIconSet, OriginalIcons, HasOriginalIcons: Boolean;
    DragOrigin: TPoint;
    Marquee: TRect;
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
    procedure FocusChanged(Sender: TObject);
    procedure FormResize(Sender: TObject);
    procedure FormShow(Sender: TObject);
    procedure FormHide(Sender: TObject);
    procedure FormClose(Sender: TObject; var CloseAction: TCloseAction);
    procedure UpdateHeader;
    procedure CollapseClick(Sender: TObject);
    procedure EyeClick(Sender: TObject);
    function Flow(Span: Integer): TSize;
    function Designer: TComponentEditorDesigner;
    function Px(N: Integer): Integer;
    function Current: TComponent;
    function Compare(const A,B: TEntry): Integer;
    function ColumnAt(X: Integer): Integer;
    function TrayShowing: Boolean;
    procedure Sync;
    procedure RefreshItems;
    procedure PositionContent;
    procedure Layout;
    procedure Arrange;
    procedure DrawSurface(Sender: TObject);
    procedure TrayMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X,Y: Integer);
    procedure TrayMouseMove(Sender: TObject; Shift: TShiftState; X,Y: Integer);
    procedure TrayMouseUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X,Y: Integer);
    procedure DoubleClick(Sender: TObject);
    procedure SelectItem(Index: Integer; Shift: TShiftState);
    function Collapsed: Boolean;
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
    Filtered, WantFilter, Busy, FromPalette, DropPending: Boolean;
    FilterHost: TTrayWindow;
    Hooked, Queued, SinglePlacement: Boolean;
    Pending: TComponent;
    procedure ConnectHook;
    procedure Added(P: TPersistent; Select: Boolean);
    procedure AfterPlacement(Data: PtrInt);
    procedure SelectAllOnForm(Sender: TObject);
    procedure ToggleOnForm(Sender: TObject);
    procedure DesignerPopup(Sender: TObject);
    procedure Tick(Sender: TObject);
    procedure Vote(R: TRegisteredComponent; var Value: Integer);
    procedure UserInput(Sender: TObject; var Msg: TLMessage);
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

function ActiveDesigner: TComponentEditorDesigner;
var F: TCustomForm;
    Root: TComponent;
    D: TIDesigner;
begin
  Result:=nil;
  if FormEditingHook=nil then Exit;
  Root:=nil;
  if GlobalDesignHook<>nil then
    if GlobalDesignHook.LookupRoot is TComponent then
      Root:=TComponent(GlobalDesignHook.LookupRoot);
  if Root<>nil then
  begin
    D:=FormEditingHook.GetDesignerByComponent(Root);
    Result:=ValidDesigner(D);
  end;
  if Result<>nil then Exit;
  F:=LazarusIDE.LastFormActivated;
  if (F<>nil) and (F.Designer is TComponentEditorDesigner) then
    Result:=ValidDesigner(F.Designer);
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
  P:=Host.Parent;
  while (P<>nil) and not P.ClassNameIs('TResizer') do P:=P.Parent;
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
    GlobalDesignHook.SetSelection(S);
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
    GlobalDesignHook.SetSelection(S);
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
    Flag('Collapsed',Opt.Collapsed);
    Flag('ShowIcons',Opt.Icons);
    Flag('FilterPalette',Opt.Filter);
    Flag('OpenedOnce',Opt.OpenedOnce);
    if not Load then C.WriteToDisk;
  finally
    C.Free;
  end;
end;

constructor TManager.Create(AOwner: TComponent);
var I: Integer;
begin
  inherited Create(AOwner);
  Opt.Filter:=True;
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
    GlobalDesignHook.RemoveHandlerPersistentAdded(@Added);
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
  if Pending<>nil then Pending.RemoveFreeNotification(Self);
  Pending:=C;
  SinglePlacement:=Select;
  Pending.FreeNotification(Self);
  if not Queued then
  begin
    Queued:=True;
    Application.QueueAsyncCall(@AfterPlacement,PtrInt(Timer));
  end;
end;

procedure TManager.AfterPlacement(Data: PtrInt);
begin
  Queued:=False;
  if (Pending<>nil) and (Data=PtrInt(Timer)) then Tick(Timer);
end;

procedure TManager.Tick(Sender: TObject);
var D: TComponentEditorDesigner;
begin
  if (Sender<>Timer) or Busy or Application.Terminated or
     (ActivePopupMenu<>nil) or (FormEditingHook=nil) or
     (GlobalDesignHook=nil) or (IDEComponentPalette=nil) or
     (Application.ModalLevel>0) then Exit;
  ConnectHook;
  Busy:=True;
  try
    if not Opt.OpenedOnce then
    begin
      if TrayWindow<>nil then
      begin
        Opt.OpenedOnce:=True;
        Settings(False);
      end
      else if ActiveDesigner<>nil then
      begin
        ShowTrayWindow(Self);
        if TrayWindow<>nil then
        begin
          Opt.OpenedOnce:=True;
          Settings(False);
        end;
      end;
    end;
    if TrayWindow<>nil then TrayWindow.Sync;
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
    FromPalette:=(C is TSpeedButton) and (Pos('PaletteBtn',C.Name)=1);
  while C<>nil do
  begin
    if (TrayWindow<>nil) and ((C=TrayWindow) or TrayWindow.IsParentOf(C)) then Exit;
    if (TrayWindow<>nil) and (C=TrayWindow.Host) then
    begin
      WantFilter:=False;
      if ((Msg.Msg=LM_LBUTTONDOWN) or (Msg.Msg=LM_RBUTTONDOWN)) and
         not Opt.Icons then TrayWindow.LeaveTraySelection;
    end;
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
    else AnchorName:=Entries[FocusIndex].Data[0];
    GlobalDesignHook.SetSelection(S);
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
      C.FillRect(B);
      if not TrayFocused then
      begin
        C.Pen.Color:=clHighlight;
        C.Brush.Style:=bsClear;
        C.Rectangle(B);
        C.Brush.Style:=bsSolid;
      end;
    end
    else if Hot=I then
    begin
      C.Brush.Color:=clBtnFace;
      C.Font.Color:=clBtnText;
      C.FillRect(B);
    end;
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
end;

procedure TTrayWindow.TrayMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X,Y: Integer);
var I: Integer;
begin
  if Designer=nil then Exit;
  Selecting:=False;
  ItemMenu:=False;
  if Manager<>nil then
  begin
    Manager.FilterHost:=Self;
    Manager.WantFilter:=Opt.Filter;
  end;
  if Scroll.CanFocus then Scroll.SetFocus
  else if CanFocus then SetFocus;
  if (Sender=Header) or (Sender=HeaderTitle) then
  begin
    if (Button<>mbLeft) or (ssDouble in Shift) then Exit;
    if IDEComponentPalette.Selected<>nil then InsertPalette;
    Exit;
  end;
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
      if Button=mbLeft then SelectItem(I,Shift)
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
  if (DragCol<0) or not (ssLeft in Shift) then
  begin
    if Sender=Surface then
    begin
      N:=ItemAt(X,Y);
      if N<>Hot then
      begin
        Hot:=N;
        if Hot>=0 then Surface.Hint:=Entries[Hot].Data[0]+' ('+Entries[Hot].Data[1]+')'
        else Surface.Hint:='';
        Surface.Invalidate;
      end;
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
begin
  if Button<>mbLeft then Exit;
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

procedure TTrayWindow.FormShow(Sender: TObject);
begin
  Sync;
end;

procedure TTrayWindow.FormHide(Sender: TObject);
begin
  ReleaseDesigner;
end;

procedure TTrayWindow.FormClose(Sender: TObject; var CloseAction: TCloseAction);
begin
  ReleaseDesigner;
  CloseAction:=caHide;
end;

procedure TTrayWindow.SurfaceLeave(Sender: TObject);
begin
  if (Sender<>Surface) or (Hot<0) then Exit;
  Hot:=-1;
  Surface.Invalidate;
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
  inherited CreateNew(AOwner);
  Caption:='Component Tray';
  SetBounds(0,0,420,220);
  BorderStyle:=bsSizeable;
  ShowInTaskBar:=stNever;
  Position:=poDesigned;
  DoubleBuffered:=True;
  Hot:=-1;
  FocusIndex:=-1;
  RevealIndex:=-1;
  DragCol:=-1;
  Dirty:=True;
  TrayMenu:=TPopupMenu.Create(Self);
  TrayMenu.OnPopup:=@BuildMenu;
  Header:=TPanel.Create(Self);
  Header.Parent:=Self;
  Header.BevelOuter:=bvNone;
  Header.Color:=clBtnFace;
  Header.Caption:='';
  Header.ShowHint:=True;
  Header.Hint:='Components';
  Header.PopupMenu:=TrayMenu;
  Header.OnMouseDown:=@TrayMouseDown;
  CollapseButton:=TSpeedButton.Create(Self);
  CollapseButton.Parent:=Header;
  CollapseButton.Align:=alLeft;
  CollapseButton.Flat:=True;
  CollapseButton.Transparent:=True;
  CollapseButton.ShowCaption:=False;
  CollapseButton.Spacing:=0;
  CollapseButton.OnClick:=@CollapseClick;
  CollapseButton.ShowHint:=True;
  CollapseButton.Hint:='Collapse or expand the tray.';
  EyeButton:=TSpeedButton.Create(Self);
  EyeButton.Parent:=Header;
  EyeButton.Align:=alRight;
  EyeButton.Flat:=True;
  EyeButton.Transparent:=True;
  EyeButton.ShowCaption:=False;
  EyeButton.Spacing:=0;
  EyeButton.GroupIndex:=1;
  EyeButton.AllowAllUp:=True;
  EyeButton.OnClick:=@EyeClick;
  EyeButton.ShowHint:=True;
  EyeButton.Hint:='Show or hide components on the form.';
  HeaderTitle:=TLabel.Create(Self);
  HeaderTitle.Parent:=Header;
  HeaderTitle.Align:=alClient;
  HeaderTitle.AutoSize:=False;
  HeaderTitle.Alignment:=taLeftJustify;
  HeaderTitle.Layout:=tlCenter;
  HeaderTitle.Transparent:=True;
  HeaderTitle.OnMouseDown:=@TrayMouseDown;
  HeaderTitle.PopupMenu:=TrayMenu;
  Scroll:=TScrollBox.Create(Self);
  Scroll.Parent:=Self;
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
  OnShow:=@FormShow;
  OnHide:=@FormHide;
  OnClose:=@FormClose;
  HeaderSize:=Px(24);
  Arrange;
  TrayWindow:=Self;
end;

destructor TTrayWindow.Destroy;
begin
  if Manager<>nil then
  begin
    if Manager.FilterHost=Self then Manager.FilterHost:=nil;
  end;
  ReleaseDesigner;
  if NameEdit<>nil then NameEdit.OnExit:=nil;
  if Scroll<>nil then
  begin
    Scroll.OnEnter:=nil;
    Scroll.OnExit:=nil;
  end;
  if CollapseButton<>nil then CollapseButton.OnClick:=nil;
  if EyeButton<>nil then EyeButton.OnClick:=nil;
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
    Host.RemoveFreeNotification(Self);
  end;
  Host:=nil;
  HasOriginalIcons:=False;
  ClearItems;
end;

procedure TTrayWindow.ClearItems;
begin
  SetLength(Entries,0);
  SetLength(Members,0);
  FreeAndNil(Editor);
  Dirty:=False;
  Selecting:=False;
  ItemMenu:=False;
  AutoExpanded:=False;
  Hot:=-1;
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
  Result:=Scale96ToForm(N);
end;

function TTrayWindow.TrayShowing: Boolean;
var C: TControl;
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
  Result:=Showing;
end;

procedure TTrayWindow.Sync;
var D: TComponentEditorDesigner;
    S: TPersistentSelectionList;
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
  if (Host<>D.Form) or not HasOriginalIcons then
  begin
    ReleaseDesigner;
    Host:=D.Form;
    if Host<>nil then Host.FreeNotification(Self);
    OriginalIcons:=D.ShowNonVisualComponents;
    HasOriginalIcons:=True;
    Dirty:=True;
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
        GlobalDesignHook.SetSelection(S);
      end;
    finally
      S.Free;
    end;
  end;
  RefreshItems;
  if (LastWidth<>ClientWidth) or (LastHeight<>ClientHeight) or
     (LastPPI<>Px(96)) then Arrange;
  if RevealIndex>=0 then
  begin
    Reveal(RevealIndex);
    RevealIndex:=-1;
  end;
end;

procedure TTrayWindow.PositionContent;
var Closed: Boolean;
begin
  Closed:=Collapsed or (Length(Entries)=0);
  Scroll.Visible:=not Closed;
  if Closed then Header.SetBounds(0,0,Max(1,ClientWidth),Max(1,ClientHeight))
  else
  begin
    Header.SetBounds(0,0,Max(1,ClientWidth),HeaderSize);
    Scroll.SetBounds(0,HeaderSize,Max(1,ClientWidth),Max(1,ClientHeight-HeaderSize));
    Layout;
  end;
  CollapseButton.Width:=HeaderSize;
  CollapseButton.Height:=HeaderSize;
  EyeButton.Width:=HeaderSize;
  EyeButton.Height:=HeaderSize;
  UpdateHeader;
end;

procedure TTrayWindow.Arrange;
var
  Closed: Boolean;
  W,I: Integer;
  Measure: TBitmap;
begin
  if InLayout or (csDestroying in ComponentState) or
     (Header=nil) or (Scroll=nil) or (Surface=nil) then Exit;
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
    Closed:=Collapsed or (Length(Entries)=0);
    if HeaderSize<=0 then HeaderSize:=Px(24);
    PositionContent;
    if Closed then Scroll.VertScrollBar.Position:=0;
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

function TTrayWindow.Compare(const A,B: TEntry): Integer;
begin
  Result:=0;
  if Opt.Group>0 then Result:=CompareText(A.Data[Opt.Group],B.Data[Opt.Group]);
  if (Result=0) and (Opt.Sort>=2) then Result:=CompareText(A.Data[1],B.Data[1]);
  if (Result=0) and (Opt.Sort in [1,3]) then Result:=CompareText(A.Data[0],B.Data[0]);
  if Result=0 then Result:=A.Ordinal-B.Ordinal;
end;

procedure TTrayWindow.RefreshItems;
var Root,C: TComponent;
    I,J,N: Integer;
    S: TPersistentSelectionList;
    R: TRegisteredComponent;
    P: TIDEPackage;
    E: TEntry;
    NeedsRepaint: Boolean;
    D: TComponentEditorDesigner;
begin
  D:=Designer;
  if D=nil then
  begin
    if Length(Entries)>0 then
    begin
      ClearItems;
      Arrange;
      Surface.Invalidate;
    end;
    Exit;
  end;
  Root:=D.LookupRoot;
  NeedsRepaint:=Dirty or (Root.ComponentCount<>Length(Members));
  if not NeedsRepaint then
    for I:=0 to High(Members) do
    begin
      C:=Root.Components[I];
      if (Members[I].Instance<>C) or (Members[I].ComponentName<>C.Name) then
      begin
        NeedsRepaint:=True;
        Break;
      end;
    end;
  if NeedsRepaint then
  begin
    SetLength(Members,Root.ComponentCount);
    Dirty:=False;
    SetLength(Entries,0);
    for I:=0 to Root.ComponentCount-1 do
    begin
      C:=Root.Components[I];
      Members[I].Instance:=C;
      Members[I].ComponentName:=C.Name;
      if (C is TControl) or (C.Name='') or (csSubComponent in C.ComponentStyle)
         or (csDestroying in C.ComponentState) or C.HasParent then Continue;
      R:=IDEComponentPalette.FindRegComponent(C.ClassType);
      if not Eligible(R) then Continue;
      E:=Default(TEntry);
      E.Comp:=C;
      E.Ordinal:=I;
      E.Data[0]:=C.Name;
      E.Data[1]:=C.ClassName;
      E.Data[2]:=R.OrigPageName;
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
      N:=Length(Entries);
      SetLength(Entries,N+1);
      J:=N;
      while (J>0) and (Compare(E,Entries[J-1])<0) do
      begin
        Entries[J]:=Entries[J-1];
        Dec(J);
      end;
      Entries[J]:=E;
    end;
    Selecting:=False;
    Hot:=-1;
    FocusIndex:=-1;
    RevealIndex:=-1;
    Arrange;
  end;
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
          AnchorName:=Entries[I].Data[0];
          RevealIndex:=I;
        end;
        NeedsRepaint:=True;
      end;
  finally
    S.Free;
  end;
  if NeedsRepaint then Surface.Invalidate;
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
var I,J,D,Best,Target: Integer;
    B,R: TRect;
begin
  RefreshItems;
  if Length(Entries)=0 then Exit;
  I:=FocusIndex;
  Target:=I;
  if (I<0) or (I>High(Entries)) then Target:=0
  else case Key of
    VK_HOME: Target:=0;
    VK_END: Target:=High(Entries);
    VK_LEFT: Target:=Max(0,I-1);
    VK_RIGHT: Target:=Min(High(Entries),I+1);
    VK_UP,VK_DOWN:
      begin
        Best:=MaxInt;
        B:=Entries[I].Box;
        for J:=0 to High(Entries) do
        begin
          R:=Entries[J].Box;
          if ((Key=VK_UP) and (R.Top>=B.Top)) or
             ((Key=VK_DOWN) and (R.Top<=B.Top)) then Continue;
          D:=Abs(R.Top-B.Top)*(Surface.Width+1)+Abs(R.Left-B.Left);
          if D<Best then
          begin
            Best:=D;
            Target:=J;
          end;
        end;
      end;
  end;
  SelectItem(Target,Shift);
  Reveal(Target);
end;

procedure TTrayWindow.UpdateHeader;
var S,ImageName: string;
    Closed: Boolean;
begin
  if (Header=nil) or (CollapseButton=nil) or (EyeButton=nil) or (HeaderTitle=nil) then Exit;
  if HeaderSize<=0 then Exit;
  Closed:=Collapsed or (Length(Entries)=0);
  if Closed then ImageName:='arrow_down' else ImageName:='arrow_up';
  if CollapseIcon<>ImageName then
  begin
    CollapseIcon:=ImageName;
    IDEImages.AssignImage(CollapseButton,ImageName,16);
  end;
  if not EyeIconSet then
  begin
    EyeIconSet:=True;
    IDEImages.AssignImage(EyeButton,'menu_view_components',16);
  end;
  CollapseButton.Enabled:=Length(Entries)>0;
  EyeButton.Down:=Opt.Icons;
  CollapseButton.Align:=alLeft;
  EyeButton.Align:=alRight;
  HeaderTitle.BorderSpacing.Left:=Px(6);
  HeaderTitle.BorderSpacing.Right:=Px(4);
  HeaderTitle.Visible:=True;
  S:=Format('Components (%d)',[Length(Entries)]);
  HeaderTitle.Canvas.Font.Assign(HeaderTitle.Font);
  if Header.ClientWidth-2*HeaderSize<HeaderTitle.Canvas.TextWidth(S)+Px(8) then
    S:=IntToStr(Length(Entries));
  HeaderTitle.Caption:=S;
end;

procedure TTrayWindow.CollapseClick(Sender: TObject);
begin
  Command(cmdCollapse);
end;

procedure TTrayWindow.EyeClick(Sender: TObject);
begin
  Command(cmdIcons);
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
          if Entries[I].Data[0]=AnchorName then A:=I;
      end
      else AnchorName:=Entries[Index].Data[0];
      for I:=Min(A,Index) to Max(A,Index) do
        if S.IndexOf(Entries[I].Comp)<0 then S.Add(Entries[I].Comp)
        else if not (ssShift in Shift) then S.Remove(Entries[I].Comp);
    end;
    if S.Count=0 then S.Add(D.LookupRoot);
    GlobalDesignHook.SetSelection(S);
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

function TTrayWindow.Collapsed: Boolean;
begin
  Result:=Opt.Collapsed and not AutoExpanded;
end;

procedure TTrayWindow.FocusAdded(C: TComponent);
var I: Integer;
begin
  for I:=0 to High(Entries) do
    if Entries[I].Comp=C then
    begin
      if Collapsed then
      begin
        AutoExpanded:=True;
        Arrange;
      end;
      if Manager.SinglePlacement or not Entries[I].Selected then SelectItem(I,[]);
      FocusIndex:=I;
      AnchorName:=C.Name;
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
  if (D=nil) or not Eligible(R) or not R.CanBeCreatedInDesigner then Exit;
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
  NewName:=Trim(NameEdit.Text);
  NameEdit.Hide;
  D:=Designer;
  if not Commit or (D=nil) or (NewName=EditingName) or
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
  if D=nil then Exit;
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
    cmdCollapse:
      begin
        Opt.Collapsed:=not Collapsed;
        AutoExpanded:=False;
      end;
    cmdFilter:
      begin
        Opt.Filter:=not Opt.Filter;
        if Manager<>nil then
        begin
          Manager.FilterHost:=Self;
          Manager.WantFilter:=Opt.Filter;
        end;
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
    if ID=cmdCollapse then Arrange
    else if ID=cmdIcons then
    begin
      Sync;
      UpdateHeader;
      Surface.Invalidate;
    end
    else if Rebuild then Sync;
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
  else P:=Header.ClientToScreen(Point(Px(8),Header.Height));
  TrayMenu.PopUp(P.X,P.Y);
end;

procedure TTrayWindow.BuildMenu(Sender: TObject);
var Root,Options,M: TMenuItem;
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
  procedure Choices(const Caption: string; Base,Value: Integer; const Titles: array of string);
  var Sub,Choice: TMenuItem;
      K: Integer;
  begin
    Sub:=Add(Options,Caption,0);
    for K:=0 to High(Titles) do
    begin
      Choice:=Add(Sub,Titles[K],Base+K);
      Choice.RadioItem:=True;
      Choice.Checked:=K=Value;
    end;
  end;
begin
  Root:=TPopupMenu(Sender).Items;
  Root.Clear;
  FreeAndNil(Editor);
  D:=Designer;
  if D=nil then Exit;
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

  if CanChange then Options:=Add(Root,'Component Tray',0) else Options:=Root;
  Choices('View',cmdView,Opt.View,['Icons','Small Icons','Details']);
  Choices('Sort by',cmdSort,Opt.Sort,['Creation Order','Name','Type','Type and Name']);
  Choices('Group by',cmdGroup,Opt.Group,['None','Type','Category','Package']);
  Add(Options,'-',0);
  if Collapsed then Add(Options,'Expand Tray',cmdCollapse)
  else Add(Options,'Collapse Tray',cmdCollapse,0,Length(Entries)>0);
  Add(Options,'-',0);
  Add(Options,'Filter Component Palette',cmdFilter).Checked:=Opt.Filter;
  Add(Options,'Show Icons on Form',cmdIcons,ShortCut(VK_H,[ssCtrl])).Checked:=Opt.Icons;
end;

procedure ShowTrayWindow(Sender: TObject);
begin
  IDEWindowCreators.ShowForm(TrayWindowName,True);
  if TrayWindow<>nil then
  begin
    TrayWindow.Sync;
    if not Opt.OpenedOnce then
    begin
      Opt.OpenedOnce:=True;
      if Manager<>nil then Manager.Settings(False);
    end;
  end;
end;

procedure CreateTrayWindow(Sender: TObject; aFormName: string;
  var AForm: TCustomForm; DoDisableAutoSizing: Boolean);
begin
  if not SameText(aFormName,TrayWindowName) then Exit;
  IDEWindowCreators.CreateForm(TrayWindow,TTrayWindow,DoDisableAutoSizing,
    LazarusIDE.OwningComponent);
  TrayWindow.Name:=aFormName;
  AForm:=TrayWindow;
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
  IDEWindowCreators.Add(TrayWindowName,@CreateTrayWindow,nil,
    '78%','50%','+18%','+25%');
end;

finalization
  FreeAndNil(Manager);
end.
