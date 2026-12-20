{ Copyright (c) 2026 Senecovian <senecovian@gmail.com>
  LGPL 2.1 or later with a linking exception. See LICENSE. }

unit ComponentTrayReg;

{$mode objfpc}{$H+}

interface

procedure Register;

implementation

uses
  Classes, SysUtils, Types, Math, TypInfo, Forms, Controls, Graphics, ExtCtrls,
  Menus, MenuIntf, StdCtrls, Buttons, LCLType, LMessages, LCLIntf, ActnList,
  ComponentReg, ComponentEditors, FormEditingIntf, PropEdits, IDEImagesIntf,
  PackageIntf, BaseIDEIntf, LazConfigStorage;

const
  ConfigFile = 'lazcomponenttray.xml';
  Columns: array[0..4] of string = ('Name','Type','Category','Package','Unit');
  Edges: array[0..3] of TAlign = (alBottom,alTop,alLeft,alRight);
  cmdEdit=1; cmdRename=2; cmdDelete=3; cmdCut=4; cmdCopy=5; cmdPaste=6;
  cmdAll=7; cmdIcons=8; cmdCollapse=9; cmdFilter=10; cmdFit=11;
  cmdView=20; cmdGroup=30; cmdEdge=40; cmdSort=50; cmdVerb=100;

type
  TOptions = record
    View, Group, Edge, Sort, Tall, Wide: Integer;
    Col: array[0..4] of Integer;
    Collapsed, Icons, Filter, AutoHeight: Boolean;
  end;

  TEntry = record
    Comp: TComponent;
    Data: array[0..4] of string;
    Glyph, Ordinal, GroupSize, LabelWidth: Integer;
    Selected: Boolean;
    Box: TRect;
  end;

  // Lazarus consults this hook for both hit testing and rubber-band selection.
  TTrayVisibility = class(TIDEComponentsMaster)
  public
    Previous: TIDEComponentsMaster;
    function DrawNonVisualComponents(ALookupRoot: TComponent): Boolean; override;
  end;

  TTray = class(TComponent)
  private
    Host: TCustomForm;
    Floating: TForm;
    Panel: TPanel;
    Header, Grip, Surface: TPaintBox;
    Scroll: TScrollBox;
    NameEdit: TEdit;
    EditingName: string;
    EditingComponent: TComponent;
    Menu: TPopupMenu;
    Editor: TBaseComponentEditor;
    Entries: array of TEntry;
    AnchorName: string;
    Members: array of record
      Instance: TComponent;
      ComponentName: string;
    end;
    DragCol, DragStart, DragSize, LastWidth, LastHeight, LastPPI: Integer;
    Hot, FocusIndex, RevealIndex, HeaderSize, RowSize, IconSize: Integer;
    InLayout, ItemMenu, Dirty, Seen, OriginalIcons: Boolean;
    Selecting, ExtendSelection: Boolean;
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
    procedure PanelResize(Sender: TObject);
    procedure DrawGrip(Sender: TObject);
    function Flow(Span: Integer): TSize;
    function Designer: TComponentEditorDesigner;
    function Px(N: Integer): Integer;
    function Current: TComponent;
    function Compare(const A,B: TEntry): Integer;
    function ColumnAt(X: Integer): Integer;
    procedure Sync;
    procedure RefreshItems;
    procedure Layout;
    procedure Arrange;
    procedure PositionFloating(N: Integer);
    procedure DrawHeader(Sender: TObject);
    procedure DrawSurface(Sender: TObject);
    procedure MouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X,Y: Integer);
    procedure MouseMove(Sender: TObject; Shift: TShiftState; X,Y: Integer);
    procedure MouseUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X,Y: Integer);
    procedure DoubleClick(Sender: TObject);
    procedure SelectItem(Index: Integer; Shift: TShiftState);
    procedure InsertPalette;
    procedure ShowKeyboardMenu;
    procedure BuildMenu(Sender: TObject);
    procedure MenuClick(Sender: TObject);
    procedure Command(ID: Integer);
  protected
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
  public
    constructor CreateFor(AHost: TCustomForm);
    destructor Destroy; override;
  end;

  TManager = class(TComponent)
  private
    Visibility: TTrayVisibility;
    PreviousPopup: TNotifyEvent;
    PopupTray: TTray;
    Timer: TTimer;
    Trays: TList;
    Filtered, WantFilter, Busy, FromPalette: Boolean;
    DropTarget: TTray;
    FilterHost: TTray;
    procedure SelectAllOnForm(Sender: TObject);
    procedure ToggleOnForm(Sender: TObject);
    procedure DesignerPopup(Sender: TObject);
    procedure Tick(Sender: TObject);
    procedure Vote(R: TRegisteredComponent; var Value: Integer);
    procedure UserInput(Sender: TObject; var Msg: TLMessage);
    procedure KeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure Changed;
    procedure Settings(Load: Boolean);
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
  end;

var
  Manager: TManager;
  Opt: TOptions;

function Eligible(R: TRegisteredComponent): Boolean;
begin
  Result := (R<>nil) and (R.OrigPageName<>'') and
    not R.ComponentClass.InheritsFrom(TControl) and
    not R.ComponentClass.InheritsFrom(TMenuItem) and
    not R.ComponentClass.InheritsFrom(TBasicAction);
end;

function TTrayVisibility.DrawNonVisualComponents(ALookupRoot: TComponent): Boolean;
var I: Integer;
    T: TTray;
    Root: TComponent;
begin
  Result:=(Previous=nil) or Previous.DrawNonVisualComponents(ALookupRoot);
  if not Result or (Manager=nil) or Opt.Icons then Exit;
  Root:=ALookupRoot;
  while (Root<>nil) and (csInline in Root.ComponentState) and
        (Root.Owner is TWinControl) do Root:=Root.Owner;
  for I:=0 to Manager.Trays.Count-1 do
  begin
    T:=TTray(Manager.Trays[I]);
    if (T.Panel.Parent<>nil) and (T.Designer<>nil) and
       (T.Designer.LookupRoot=Root) then Exit(False);
  end;
end;

function TTray.OnCanvas(C: TControl): Boolean;
var P: TWinControl;
begin
  Result:=False;
  if (Host=nil) or (C=nil) then Exit;
  if (C=Host) or Host.IsParentOf(C) then Exit(True);
  // DockedFormEditor redirects keystrokes through a focus control in TResizer.
  P:=Host.Parent;
  while (P<>nil) and not P.ClassNameIs('TResizer') do P:=P.Parent;
  Result:=(P<>nil) and ((C=P) or P.IsParentOf(C));
end;

procedure TTray.LeaveTraySelection;
var S: TPersistentSelectionList;
    I,N: Integer;
begin
  // Drop the previous tray selection before Lazarus tests its resize handles.
  if (Designer=nil) or (GlobalDesignHook.LookupRoot<>Designer.LookupRoot) then Exit;
  S:=TPersistentSelectionList.Create;
  try
    GlobalDesignHook.GetSelection(S);
    N:=S.Count;
    for I:=S.Count-1 downto 0 do
      if not (S[I] is TControl) then S.Delete(I);
    if N=S.Count then Exit;
    if S.Count=0 then S.Add(Designer.LookupRoot);
    GlobalDesignHook.SetSelection(S);
  finally
    S.Free;
  end;
end;

procedure TTray.SelectControls(Step: Integer);
var Root,C: TComponent;
    S: TPersistentSelectionList;
    I,Start,Idx: Integer;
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
  Root:=Designer.LookupRoot;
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
  if (Sender is TIDEMenuItem) and (PopupTray<>nil) and (PopupTray.Designer<>nil) then
    PopupTray.SelectControls(0);
end;

procedure TManager.ToggleOnForm(Sender: TObject);
begin
  if (Sender is TIDEMenuItem) and (PopupTray<>nil) and (PopupTray.Designer<>nil) then
    PopupTray.Command(cmdIcons);
end;

procedure TManager.DesignerPopup(Sender: TObject);
var All,Icons: TIDEMenuItem;
    T: TTray;
    I: Integer;
begin
  if Assigned(PreviousPopup) then PreviousPopup(Sender);
  if not (Sender is TPopupMenu) or (DesignerMenuRoot=nil) or
     (DesignerMenuRoot.MenuItem<>TPopupMenu(Sender).Items) or
     (DesignerMenuSectionClipboard=nil) or (DesignerMenuSectionMisc=nil) then Exit;

  // TDesigner rebinds these two commands to itself on every BuildPopupMenu.
  // Match that exact instance so other designers keep their own commands.
  All:=DesignerMenuSectionClipboard.FindByName('Select All');
  Icons:=DesignerMenuSectionMisc.FindByName('Show non visual components');
  if (All=nil) or not Assigned(All.OnClick) then Exit;
  for I:=0 to Trays.Count-1 do
  begin
    T:=TTray(Trays[I]);
    if not T.Panel.Showing or (T.Designer=nil) or
       (TMethod(All.OnClick).Data<>Pointer(T.Designer)) then Continue;
    PopupTray:=T;
    if not Opt.Icons then All.OnClick:=@SelectAllOnForm;
    if (Icons<>nil) and (TMethod(Icons.OnClick).Data=Pointer(T.Designer)) then
      Icons.OnClick:=@ToggleOnForm;
    Exit;
  end;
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
    Number('Position',Opt.Edge,0,3);
    Number('Sort',Opt.Sort,0,3);
    Number('Height',Opt.Tall,48,2000);
    Flag('AutoHeight',Opt.AutoHeight);
    Number('Width',Opt.Wide,132,2000);
    for I:=0 to 4 do Number('Columns/'+Columns[I],Opt.Col[I],44,1600);
    Flag('Collapsed',Opt.Collapsed);
    Flag('ShowIcons',Opt.Icons);
    Flag('FilterPalette',Opt.Filter);
    if not Load then C.WriteToDisk;
  finally
    C.Free;
  end;
end;

constructor TManager.Create(AOwner: TComponent);
var I: Integer;
begin
  inherited Create(AOwner);
  Trays:=TList.Create;
  Opt.AutoHeight:=True;
  Opt.Tall:=88;
  Opt.Wide:=212;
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
  Timer:=TTimer.Create(Self);
  Timer.Interval:=180;
  Timer.OnTimer:=@Tick;
  Timer.Enabled:=True;
end;

destructor TManager.Destroy;
var I: Integer;
begin
  if Timer<>nil then Timer.Enabled:=False;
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
  for I:=Trays.Count-1 downto 0 do TObject(Trays[I]).Free;
  Trays.Free;
  Manager:=nil;
  inherited Destroy;
end;

procedure TManager.Changed;
var I: Integer;
begin
  for I:=0 to Trays.Count-1 do TTray(Trays[I]).Dirty:=True;
  if not Opt.Filter then WantFilter:=False;
  Settings(False);
end;

procedure TManager.Vote(R: TRegisteredComponent; var Value: Integer);
begin
  if not Eligible(R) then Value:=-1000;
end;

procedure TManager.Tick(Sender: TObject);
var I,J: Integer;
    D: TIDesigner;
    F: TCustomForm;
    T: TTray;
begin
  if (Sender<>Timer) or Busy or Application.Terminated or
     (ActivePopupMenu<>nil) or (FormEditingHook=nil) or
     (GlobalDesignHook=nil) or (IDEComponentPalette=nil) or
     (Application.ModalLevel>0) then Exit;
  Busy:=True;
  try
    for I:=0 to Trays.Count-1 do TTray(Trays[I]).Seen:=False;
    for I:=0 to FormEditingHook.DesignerCount-1 do
    begin
      D:=FormEditingHook.Designer[I];
      if not (D is TComponentEditorDesigner) or not (D.LookupRoot is TWinControl) then Continue;
      F:=TComponentEditorDesigner(D).Form;
      if (F=nil) or (csDestroying in F.ComponentState) then Continue;
      T:=nil;
      for J:=0 to Trays.Count-1 do
        if TTray(Trays[J]).Host=F then T:=TTray(Trays[J]);
      if T=nil then
      begin
        if not F.Showing then Continue;
        T:=TTray.CreateFor(F);
        Trays.Add(T);
      end;
      T.Seen:=True;
      T.Sync;
    end;
    for I:=Trays.Count-1 downto 0 do
    begin
      T:=TTray(Trays[I]);
      if T.Seen then Continue;
      if PopupTray=T then PopupTray:=nil;
      if DropTarget=T then DropTarget:=nil;
      if FilterHost=T then FilterHost:=nil;
      Trays.Delete(I);
      T.Free;
    end;
    if (FilterHost=nil) or not FilterHost.Panel.Showing then WantFilter:=False;
    if DropTarget<>nil then
    begin
      T:=DropTarget;
      DropTarget:=nil;
      if T.Panel.Showing then T.InsertPalette;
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
    I: Integer;
    T: TTray;
begin
  if Application.ModalLevel>0 then Exit;
  // A standalone designer consumes CN_KEYDOWN before the LCL key events.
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
    for I:=0 to Trays.Count-1 do
    begin
      T:=TTray(Trays[I]);
      if T.Panel.Showing and PtInRect(T.Panel.ClientRect,T.Panel.ScreenToClient(P)) then
      begin
        DropTarget:=T;
        Exit;
      end;
    end;
    Exit;
  end;
  if ((Msg.Msg=LM_KEYDOWN) or (Msg.Msg=CN_KEYDOWN)) and (Sender is TControl) then
    C:=TControl(Sender)
  else C:=FindControlAtPosition(P,True);
  if Msg.Msg=LM_LBUTTONDOWN then
    FromPalette:=(C is TSpeedButton) and (Pos('PaletteBtn',C.Name)=1);
  while C<>nil do
  begin
    for I:=0 to Trays.Count-1 do
    begin
      T:=TTray(Trays[I]);
      if C=T.Panel then Exit;
      if C=T.Host then
      begin
        WantFilter:=False;
        if ((Msg.Msg=LM_LBUTTONDOWN) or (Msg.Msg=LM_RBUTTONDOWN)) and
           not Opt.Icons then T.LeaveTraySelection;
      end;
    end;
    if (csDesigning in C.ComponentState) or C.ClassNameIs('TIDESynEditor') or
       C.ClassNameIs('TResizer') or C.ClassNameIs('TSourcePageControl') then
      WantFilter:=False;
    C:=C.Parent;
  end;
end;

procedure TManager.KeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
var I,ID: Integer;
    T: TTray;
begin
  if Application.ModalLevel>0 then Exit;
  for I:=0 to Trays.Count-1 do
  begin
    T:=TTray(Trays[I]);
    if (T.Designer=nil) or not T.Panel.Showing then Continue;
    if Sender=T.NameEdit then
    begin
      if (Key=VK_ESCAPE) or (Key=VK_RETURN) then
      begin
        ID:=Key;
        Key:=0;
        T.FinishRename(ID=VK_RETURN);
        if T.Scroll.CanFocus then T.Scroll.SetFocus;
      end;
      Exit;
    end;
    if (Sender<>T.Scroll) and (Sender<>T.Panel) then
    begin
      if Opt.Icons or not (Sender is TControl) or not T.OnCanvas(TControl(Sender)) then Continue;
      if (Key=VK_TAB) and ((Shift=[]) or (Shift=[ssShift])) then
      begin
        Key:=0;
        T.SelectControls(IfThen(ssShift in Shift,-1,1));
      end
      else if (Key=VK_A) and (Shift=[ssCtrl]) then
      begin
        Key:=0;
        T.SelectControls(0);
      end;
      Exit;
    end;
    if ((Key=VK_F10) and (Shift=[ssShift])) or (Key=VK_APPS) then
    begin
      Key:=0;
      T.ShowKeyboardMenu;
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
            T.Navigate(Key,Shift);
            Key:=0;
          end;
        VK_ESCAPE:
          begin
            if T.Selecting then
            begin
              T.Selecting:=False;
              T.Surface.Invalidate;
            end
            else T.SelectItem(-1,[]);
            Key:=0;
          end;
        VK_DELETE: ID:=cmdDelete;
        VK_RETURN: ID:=cmdEdit;
        VK_F2: ID:=cmdRename;
      end;
    if ID<>0 then
    begin
      Key:=0;
      T.Command(ID);
    end;
    Exit;
  end;
end;

constructor TTray.CreateFor(AHost: TCustomForm);
  function Area(AParent: TWinControl): TPaintBox;
  begin
    Result:=TPaintBox.Create(Self);
    Result.Parent:=AParent;
    Result.OnMouseDown:=@MouseDown;
    Result.OnMouseUp:=@MouseUp;
    Result.OnMouseMove:=@MouseMove;
    Result.OnDblClick:=@DoubleClick;
    Result.PopupMenu:=Menu;
  end;
begin
  inherited Create(nil);
  Host:=AHost;
  Host.FreeNotification(Self);
  OriginalIcons:=Designer.ShowNonVisualComponents;
  Hot:=-1;
  FocusIndex:=-1;
  RevealIndex:=-1;
  DragCol:=-1;
  Dirty:=True;
  Menu:=TPopupMenu.Create(Self);
  Menu.OnPopup:=@BuildMenu;
  Panel:=TPanel.Create(Self);
  Panel.BevelOuter:=bvNone;
  Panel.AutoSize:=False;
  Panel.DoubleBuffered:=True;
  Panel.Caption:='';
  Panel.TabStop:=True;
  Panel.Visible:=False;
  Header:=Area(Panel);
  Header.OnPaint:=@DrawHeader;
  Header.Hint:='Double-click to collapse or expand. The eye toggles icons on the form.';
  Header.ShowHint:=True;
  Grip:=Area(Panel);
  Grip.OnPaint:=@DrawGrip;
  Grip.ShowHint:=True;
  Grip.Hint:='Drag to resize. Double-click to fit.';
  Scroll:=TScrollBox.Create(Self);
  Scroll.Parent:=Panel;
  Scroll.DoubleBuffered:=True;
  Scroll.VertScrollBar.Tracking:=True;
  Scroll.HorzScrollBar.Tracking:=True;
  Scroll.BorderStyle:=bsNone;
  Scroll.TabStop:=True;
  Scroll.Color:=clWindow;
  Scroll.PopupMenu:=Menu;
  Scroll.OnEnter:=@FocusChanged;
  Scroll.OnExit:=@FocusChanged;
  Scroll.OnMouseDown:=@MouseDown;
  Surface:=Area(Scroll);
  Surface.OnPaint:=@DrawSurface;
  Surface.OnMouseLeave:=@SurfaceLeave;
  Surface.ShowHint:=True;
  NameEdit:=TEdit.Create(Self);
  NameEdit.Visible:=False;
  NameEdit.Parent:=Panel;
  NameEdit.OnExit:=@NameExit;
  Panel.OnResize:=@PanelResize;
end;

destructor TTray.Destroy;
begin
  if (Designer<>nil) and not Application.Terminated then
    Designer.ShowNonVisualComponents:=OriginalIcons;
  if Panel<>nil then Panel.OnResize:=nil;
  if NameEdit<>nil then NameEdit.OnExit:=nil;
  if Scroll<>nil then
  begin
    Scroll.OnEnter:=nil;
    Scroll.OnExit:=nil;
  end;
  Editor.Free;
  inherited Destroy;
end;

procedure TTray.Notification(AComponent: TComponent; Operation: TOperation);
begin
  if (Operation=opRemove) and (AComponent=Host) then Host:=nil;
  inherited Notification(AComponent,Operation);
end;

function TTray.Designer: TComponentEditorDesigner;
begin
  Result:=nil;
  if (Host<>nil) and not (csDestroying in Host.ComponentState) and
     (Host.Designer is TComponentEditorDesigner) then
    Result:=TComponentEditorDesigner(Host.Designer);
end;

function TTray.Px(N: Integer): Integer;
begin
  if (Panel.Parent<>nil) and (GetParentForm(Panel)<>nil) then
    Result:=Panel.Scale96ToForm(N)
  else Result:=MulDiv(N,Screen.PixelsPerInch,96);
end;

procedure TTray.Sync;
var C: TWinControl;
    S: TPersistentSelectionList;
    D: TComponentEditorDesigner;
begin
  D:=Designer;
  if D=nil then Exit;
  if not Host.Showing then
  begin
    Panel.Hide;
    if Floating<>nil then Floating.Hide;
    Exit;
  end;
  C:=Host.Parent;
  if C<>nil then
  begin
    while (C<>nil) and not C.ClassNameIs('TResizer') do C:=C.Parent;
    if C=nil then
    begin
      Panel.Hide;
      Panel.Parent:=nil;
      Exit;
    end;
    C:=C.Parent;
    if (C=nil) or (csDestroying in C.ComponentState) then Exit;
    if Floating<>nil then Floating.Hide;
  end
  else
  begin
    if Floating=nil then
    begin
      Floating:=TForm.CreateNew(Self);
      Floating.BorderStyle:=bsNone;
      Floating.ShowInTaskBar:=stNever;
      Floating.Position:=poDesigned;
      Floating.PopupMode:=pmExplicit;
      Floating.PopupParent:=Host;
    end;
    C:=Floating;
  end;
  if Panel.Parent<>C then
  begin
    Panel.Parent:=C;
    Dirty:=True;
  end;
  // Hiding icons clears non-visual selections in TDesigner. Preserve the
  // shared inspector selection, including mixed visual/non-visual selections.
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
  if (Panel.Parent=Floating) and Panel.Visible then
    PositionFloating(IfThen(Opt.Edge<2,Panel.Height,Panel.Width));
  if not Panel.Visible or
     (LastWidth<>Panel.Parent.ClientWidth) or (LastHeight<>Panel.Parent.ClientHeight)
     or (LastPPI<>Px(96)) then Arrange;
  Panel.Show;
  if (C=Floating) and not Floating.Visible then Floating.Visible:=True;
  if RevealIndex>=0 then
  begin
    Reveal(RevealIndex);
    RevealIndex:=-1;
  end;
end;

procedure TTray.PositionFloating(N: Integer);
var R: TRect;
    X,Y,W,H: Integer;
begin
  R:=Host.Monitor.WorkareaRect;
  X:=Host.Left;
  Y:=Host.Top;
  W:=Min(Host.Width,R.Right-R.Left);
  H:=Min(Host.Height,R.Bottom-R.Top);
  if Opt.Edge<2 then
  begin
    H:=Min(N,Max(HeaderSize,(R.Bottom-R.Top) div 2));
    if Opt.Edge=0 then Y:=Host.Top+Host.Height else Dec(Y,H);
    if (Y+H>R.Bottom) and (Host.Top-H>=R.Top) then Y:=Host.Top-H
    else if (Y<R.Top) and (Host.Top+Host.Height+H<=R.Bottom) then Y:=Host.Top+Host.Height;
  end
  else
  begin
    W:=Min(N,Max(HeaderSize,(R.Right-R.Left) div 2));
    if Opt.Edge=2 then Dec(X,W) else X:=Host.Left+Host.Width;
    if (X+W>R.Right) and (Host.Left-W>=R.Left) then X:=Host.Left-W
    else if (X<R.Left) and (Host.Left+Host.Width+W<=R.Right) then X:=Host.Left+Host.Width;
  end;
  X:=EnsureRange(X,R.Left,R.Right-W);
  Y:=EnsureRange(Y,R.Top,R.Bottom-H);
  if (Floating.Left<>X) or (Floating.Top<>Y) or
     (Floating.Width<>W) or (Floating.Height<>H) then Floating.SetBounds(X,Y,W,H);
end;

procedure TTray.PanelResize(Sender: TObject);
begin
  if (Sender=Panel) and not InLayout and Panel.Visible and (Panel.Parent<>nil) and
     not (csDestroying in ComponentState) and (Designer<>nil) then Arrange;
end;

procedure TTray.Arrange;
var Side,Closed: Boolean;
    N,G,Available,Minimum,W,H,X,Y,I: Integer;
    Measure: TBitmap;
    Extent: TSize;
begin
  if InLayout or (Panel.Parent=nil) or (Host=nil) then Exit;
  InLayout:=True;
  try
    Side:=Opt.Edge>=2;
    Closed:=Opt.Collapsed or (Length(Entries)=0);
    Measure:=TBitmap.Create;
    try
      Measure.SetSize(1,1);
      Measure.Canvas.Font.Assign(Panel.Font);
      Measure.Canvas.Font.PixelsPerInch:=Px(96);
      H:=Measure.Canvas.TextHeight('Ag');
      HeaderSize:=Max(Px(24),H+Px(8));
      IconSize:=Px(IfThen(Opt.View=0,24,16));
      RowSize:=Max(H,IconSize)+Px(8);
      for I:=0 to High(Entries) do
        Entries[I].LabelWidth:=Measure.Canvas.TextWidth(Entries[I].Data[0]);
    finally
      Measure.Free;
    end;
    G:=Px(5);
    N:=HeaderSize;
    if not Closed then
    begin
      if Side then N:=Max(Px(132),Px(Opt.Wide))
      else
      begin
        W:=Panel.Parent.ClientWidth;
        if Panel.Parent=Floating then W:=Host.Width;
        Minimum:=HeaderSize+G+RowSize+Px(12);
        if Opt.View=2 then Inc(Minimum,HeaderSize+GetSystemMetrics(SM_CYHSCROLL));
        if Opt.Group>0 then Inc(Minimum,HeaderSize);
        if Opt.AutoHeight then
        begin
          Extent:=Flow(Max(1,W));
          N:=HeaderSize+G+Extent.cy;
          if Extent.cx>W then Inc(N,GetSystemMetrics(SM_CYHSCROLL));
          N:=EnsureRange(N,Minimum,Minimum+2*(RowSize+Px(4)));
        end
        else N:=Max(Minimum,Px(Opt.Tall));
      end;
    end;
    Panel.DisableAlign;
    try
      if Panel.Parent=Floating then
      begin
        PositionFloating(N);
        Panel.Align:=alClient;
      end
      else
      begin
        Panel.Align:=Edges[Opt.Edge];
        Available:=IfThen(Side,Panel.Parent.ClientWidth,Panel.Parent.ClientHeight);
        N:=Min(N,Max(HeaderSize,Available div 2));
        if Side then Panel.Width:=N else Panel.Height:=N;
      end;
      W:=Panel.ClientWidth;
      H:=Panel.ClientHeight;
      X:=0;
      Y:=0;
      Grip.Visible:=not Closed;
      if not Closed then
      begin
        case Opt.Edge of
          0: begin Grip.SetBounds(0,0,W,G); Y:=G; end;
          1: Grip.SetBounds(0,H-G,W,G);
          2: Grip.SetBounds(W-G,0,G,H);
          3: begin Grip.SetBounds(0,0,G,H); X:=G; end;
        end;
        if Side then
        begin
          Grip.Cursor:=crHSplit;
          Dec(W,G);
        end
        else
        begin
          Grip.Cursor:=crVSplit;
          Dec(H,G);
        end;
      end;
      Scroll.Visible:=not Closed;
      if Closed then Header.SetBounds(0,0,W,H)
      else
      begin
        Header.SetBounds(X,Y,W,HeaderSize);
        Scroll.SetBounds(X,Y+HeaderSize,W,Max(1,H-HeaderSize));
        Layout;
      end;
      LastWidth:=Panel.Parent.ClientWidth;
      LastHeight:=Panel.Parent.ClientHeight;
      LastPPI:=Px(96);
    finally
      Panel.EnableAlign;
    end;
  finally
    InLayout:=False;
  end;
end;

function TTray.Compare(const A,B: TEntry): Integer;
begin
  Result:=0;
  if Opt.Group>0 then Result:=CompareText(A.Data[Opt.Group],B.Data[Opt.Group]);
  if (Result=0) and (Opt.Sort>=2) then Result:=CompareText(A.Data[1],B.Data[1]);
  if (Result=0) and (Opt.Sort in [1,3]) then Result:=CompareText(A.Data[0],B.Data[0]);
  if Result=0 then Result:=A.Ordinal-B.Ordinal;
end;

procedure TTray.RefreshItems;
var Root,C: TComponent;
    I,J,N: Integer;
    S: TPersistentSelectionList;
    R: TRegisteredComponent;
    P: TIDEPackage;
    E: TEntry;
    Repaint: Boolean;
begin
  Root:=Designer.LookupRoot;
  // Compare identities before dereferencing cached components. A deletion and
  // an insertion between timer ticks may leave ComponentCount unchanged.
  Repaint:=Dirty or (Root.ComponentCount<>Length(Members));
  if not Repaint then
    for I:=0 to High(Members) do
    begin
      C:=Root.Components[I];
      if (Members[I].Instance<>C) or (Members[I].ComponentName<>C.Name) then
      begin
        Repaint:=True;
        Break;
      end;
    end;
  if Repaint then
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
      E.Glyph:=IDEImages.GetImageIndex(E.Data[4]+'.'+E.Data[1],24);
      if E.Glyph<0 then E.Glyph:=IDEImages.GetImageIndex(E.Data[1],24);
      if E.Glyph<0 then E.Glyph:=IDEImages.GetImageIndex('default',24);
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
    Header.Invalidate;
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
        Repaint:=True;
      end;
  finally
    S.Free;
  end;
  if Repaint then Surface.Invalidate;
end;

function TTray.Flow(Span: Integer): TSize;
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
    begin
      W:=Min(Limit,Entries[I].LabelWidth+IconSize+Px(24));
      if Opt.Edge>=2 then W:=Limit;
    end;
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

procedure TTray.Layout;
var Extent: TSize;
    W,H: Integer;
begin
  W:=Max(1,Scroll.Width);
  H:=Scroll.Height;
  Extent:=Flow(W);
  if Extent.cx>W then Dec(H,GetSystemMetrics(SM_CYHSCROLL));
  if Extent.cy>H then
    Extent:=Flow(Max(1,Scroll.VertScrollBar.ClientSizeWithBar));
  Scroll.VertScrollBar.Increment:=Max(1,RowSize);
  Surface.SetBounds(-Scroll.HorzScrollBar.Position,-Scroll.VertScrollBar.Position,
    Extent.cx,Max(Extent.cy,H));
  Surface.Invalidate;
end;

procedure TTray.Reveal(Index: Integer);
var B: TRect;
begin
  if (Index<0) or (Index>High(Entries)) or not Scroll.Showing then Exit;
  B:=Entries[Index].Box;
  with Scroll.VertScrollBar do
    if B.Top<Position then Position:=Max(0,B.Top-Px(4))
    else if B.Bottom>Position+Scroll.ClientHeight then
      Position:=B.Bottom-Scroll.ClientHeight+Px(4);
end;

function TTray.ItemAt(X,Y: Integer): Integer;
var I: Integer;
begin
  for I:=0 to High(Entries) do
    if PtInRect(Entries[I].Box,Point(X,Y)) then Exit(I);
  Result:=-1;
end;

procedure TTray.FocusChanged(Sender: TObject);
begin
  if (Sender=Scroll) and (Surface<>nil) and not (csDestroying in ComponentState) then
    Surface.Invalidate;
end;

procedure TTray.SurfaceLeave(Sender: TObject);
begin
  if (Sender<>Surface) or (Hot<0) then Exit;
  Hot:=-1;
  Surface.Invalidate;
end;

procedure TTray.Navigate(Key: Word; Shift: TShiftState);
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

procedure LabelIn(C: TCanvas; R: TRect; const S: string; Center: Boolean=False);
var Flags: Cardinal;
begin
  Flags:=DT_SINGLELINE or DT_VCENTER or DT_END_ELLIPSIS or DT_NOPREFIX;
  if Center then Flags:=Flags or DT_CENTER;
  C.Brush.Style:=bsClear;
  DrawText(C.Handle,PChar(S),Length(S),R,Flags);
  C.Brush.Style:=bsSolid;
end;

procedure TTray.DrawGrip(Sender: TObject);
var C: TCanvas;
    X,Y: Integer;
begin
  C:=TPaintBox(Sender).Canvas;
  C.Brush.Color:=clBtnFace;
  C.FillRect(Grip.ClientRect);
  C.Pen.Color:=clBtnShadow;
  X:=Grip.Width div 2;
  Y:=Grip.Height div 2;
  if Opt.Edge<2 then C.Line(X-Px(16),Y,X+Px(16),Y)
  else C.Line(X,Y-Px(16),X,Y+Px(16));
end;

procedure TTray.DrawHeader(Sender: TObject);
var C: TCanvas;
    X,Y,N: Integer;
    R: TRect;
    Closed,Vertical: Boolean;
    Title: string;
begin
  C:=TPaintBox(Sender).Canvas;
  C.Brush.Color:=clBtnFace;
  C.FillRect(Header.ClientRect);
  C.Font.Assign(Panel.Font);
  C.Font.Color:=clBtnText;
  C.Pen.Color:=clBtnText;
  Closed:=Opt.Collapsed or (Length(Entries)=0);
  Vertical:=Closed and (Opt.Edge>=2);
  X:=HeaderSize div 2;
  Y:=X;
  N:=Max(2,Px(4));
  C.Pen.Width:=Max(1,Px(1));
  if Closed then
    C.Polyline([Point(X-N div 2,Y-N),Point(X+N div 2,Y),Point(X-N div 2,Y+N)])
  else
    C.Polyline([Point(X-N,Y-N div 2),Point(X,Y+N div 2),Point(X+N,Y-N div 2)]);
  if Vertical then Y:=Header.Height-HeaderSize div 2
  else
  begin
    X:=Header.Width-HeaderSize div 2;
    R:=Rect(HeaderSize,0,Header.Width-HeaderSize,Header.Height);
    Title:=Format('Components (%d)',[Length(Entries)]);
    if R.Right-R.Left<C.TextWidth(Title) then Title:=IntToStr(Length(Entries));
    LabelIn(C,R,Title);
  end;
  C.Ellipse(X-2*N,Y-N,X+2*N,Y+N);
  C.Brush.Color:=clBtnText;
  C.Ellipse(X-N div 2,Y-N div 2,X+N div 2,Y+N div 2);
  if not Opt.Icons then C.Line(X-2*N,Y+2*N,X+2*N,Y-2*N);
end;

function TTray.Highlighted(Index: Integer): Boolean;
var Overlap: TRect;
begin
  Result:=Entries[Index].Selected;
  if not Selecting then Exit;
  if not ExtendSelection then Result:=False;
  Overlap:=Rect(0,0,0,0);
  if IntersectRect(Overlap,Entries[Index].Box,Marquee) then Result:=not Result;
end;

procedure TTray.MoveMarquee(X,Y: Integer);
begin
  Marquee:=Rect(Min(X,DragOrigin.X),Min(Y,DragOrigin.Y),
    Max(X,DragOrigin.X),Max(Y,DragOrigin.Y));
  Surface.Invalidate;
end;

procedure TTray.FinishMarquee;
var S: TPersistentSelectionList;
    I: Integer;
begin
  if not Selecting then Exit;
  if Designer=nil then
  begin
    Selecting:=False;
    Exit;
  end;
  // Components can be removed between mouse messages.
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
    if S.Count=0 then S.Add(Designer.LookupRoot)
    else AnchorName:=Entries[FocusIndex].Data[0];
    GlobalDesignHook.SetSelection(S);
  finally
    S.Free;
  end;
  if Designer<>nil then RefreshItems;
  Surface.Invalidate;
end;

procedure TTray.DrawSurface(Sender: TObject);
var C: TCanvas;
    I,J,X,Y,N: Integer;
    R,B,Clip: TRect;
    Active: Boolean;
begin
  C:=TPaintBox(Sender).Canvas;
  C.Font.Assign(Panel.Font);
  C.Font.Color:=clWindowText;
  C.Brush.Color:=clWindow;
  Clip:=C.ClipRect;
  C.FillRect(Clip);
  Active:=Scroll.Focused or Panel.Focused;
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
      if Active then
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
      if not Active then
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
    if Entries[I].Glyph>=0 then
      IDEImages.Images_24.StretchDraw(C,Entries[I].Glyph,Rect(X,Y,X+N,Y+N));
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

function TTray.ColumnAt(X: Integer): Integer;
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

procedure TTray.MouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X,Y: Integer);
var I: Integer;
begin
  if Designer=nil then Exit;
  Selecting:=False;
  ItemMenu:=False;
  if Sender=Grip then
  begin
    if (Button<>mbLeft) or (ssDouble in Shift) then Exit;
    DragCol:=-2;
    if Opt.Edge>=2 then
    begin
      DragStart:=Mouse.CursorPos.X;
      DragSize:=Panel.Width;
    end
    else
    begin
      DragStart:=Mouse.CursorPos.Y;
      DragSize:=Panel.Height;
    end;
    Exit;
  end;
  Manager.FilterHost:=Self;
  Manager.WantFilter:=Opt.Filter;
  if Scroll.CanFocus then Scroll.SetFocus
  else if Panel.CanFocus then Panel.SetFocus;
  if Sender=Header then
  begin
    if (Button<>mbLeft) or (ssDouble in Shift) then Exit;
    if (Opt.Edge>=2) and (Opt.Collapsed or (Length(Entries)=0)) then
    begin
      if Y<HeaderSize then Command(cmdCollapse)
      else if Y>=Header.Height-HeaderSize then Command(cmdIcons)
      else InsertPalette;
    end
    else if X<HeaderSize then Command(cmdCollapse)
    else if X>=Header.Width-HeaderSize then Command(cmdIcons)
    else InsertPalette;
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

procedure TTray.MouseMove(Sender: TObject; Shift: TShiftState; X,Y: Integer);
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
  if (DragCol=-1) or not (ssLeft in Shift) then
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
  if DragCol=-2 then
  begin
    if Opt.Edge<2 then Delta:=Mouse.CursorPos.Y-DragStart;
    if Opt.Edge in [0,3] then Delta:=-Delta;
  end;
  N:=MulDiv(DragSize+Delta,96,Max(1,Px(96)));
  if DragCol>=0 then Opt.Col[DragCol]:=EnsureRange(N,44,1600)
  else if Opt.Edge<2 then
  begin
    Opt.AutoHeight:=False;
    Opt.Tall:=EnsureRange(N,48,2000);
  end
  else Opt.Wide:=EnsureRange(N,132,2000);
  Arrange;
end;

procedure TTray.MouseUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X,Y: Integer);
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
  Manager.Changed;
end;

procedure TTray.DoubleClick(Sender: TObject);
begin
  if Sender=Grip then Command(cmdFit)
  else if Sender=Header then Command(cmdCollapse)
  else if (Sender=Surface) and (ItemAt(Surface.ScreenToClient(Mouse.CursorPos).X,
    Surface.ScreenToClient(Mouse.CursorPos).Y)>=0) then Command(cmdEdit);
end;

procedure TTray.SelectItem(Index: Integer; Shift: TShiftState);
var S: TPersistentSelectionList;
    I,A: Integer;
begin
  S:=TPersistentSelectionList.Create;
  try
    if (ssCtrl in Shift) and (GlobalDesignHook.LookupRoot=Designer.LookupRoot) then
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
    if S.Count=0 then S.Add(Designer.LookupRoot);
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

procedure TTray.InsertPalette;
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
  Manager.FilterHost:=Self;
  Manager.WantFilter:=Opt.Filter;
  if GlobalDesignHook.LookupRoot<>D.LookupRoot then SelectItem(-1,[]);
  if not FormEditingHook.GetDefaultComponentPosition(K,D.LookupRoot,X,Y) then Exit;
  D.AddComponent(R,K,D.LookupRoot,X,Y,0,0);

  Dirty:=True;
end;

function TTray.Current: TComponent;
var I: Integer;
begin
  Result:=nil;
  for I:=0 to High(Entries) do
    if Entries[I].Selected then Exit(Entries[I].Comp);
end;

procedure TTray.BeginRename(C: TComponent);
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

procedure TTray.NameExit(Sender: TObject);
begin
  if (Sender=NameEdit) and not (csDestroying in ComponentState) then FinishRename(True);
end;

procedure TTray.FinishRename(Commit: Boolean);
var C: TComponent;
    Prop: TComponentNamePropertyEditor;
    NewName: string;
begin
  C:=EditingComponent;
  if C=nil then Exit;
  EditingComponent:=nil;
  NewName:=Trim(NameEdit.Text);
  NameEdit.Hide;
  if not Commit or (Designer=nil) or (NewName=EditingName) or
     (Designer.LookupRoot.FindComponent(EditingName)<>C) then Exit;
  // Use the same validation and rename notifications as the Object Inspector.
  Prop:=TComponentNamePropertyEditor.Create(Designer.PropertyEditorHook,1);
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

procedure TTray.Command(ID: Integer);
var C: TComponent;
    D: TComponentEditorDesigner;
    S: TPersistentSelectionList;
    I,J: Integer;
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
    // Do not delete visual controls as a side effect of a mixed selection.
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
    cmdCollapse: Opt.Collapsed:=not Opt.Collapsed;
    cmdFilter:
      begin
        Opt.Filter:=not Opt.Filter;
        Manager.FilterHost:=Self;
        Manager.WantFilter:=Opt.Filter;
      end;
    cmdFit:
      if Opt.Edge<2 then Opt.AutoHeight:=True
      else Opt.Wide:=212;
    cmdView..cmdView+2: Opt.View:=ID-cmdView;
    cmdGroup..cmdGroup+3: Opt.Group:=ID-cmdGroup;
    cmdEdge..cmdEdge+3: Opt.Edge:=ID-cmdEdge;
    cmdSort..cmdSort+3: Opt.Sort:=ID-cmdSort;
  end;
  if ID>=cmdIcons then
  begin
    Manager.Changed;
    Sync;
  end;
end;

procedure TTray.MenuClick(Sender: TObject);
begin
  Command(TMenuItem(Sender).Tag);
end;

procedure TTray.ShowKeyboardMenu;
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
  Menu.PopUp(P.X,P.Y);
end;

procedure TTray.BuildMenu(Sender: TObject);
var Root,Options,M: TMenuItem;
    C: TComponent;
    I,Count: Integer;
    S: TPersistentSelectionList;
    CanEdit,CanChange: Boolean;
  function Add(ParentItem: TMenuItem; const Caption: string; ID: Integer;
    Key: TShortCut=0; Enabled: Boolean=True): TMenuItem;
  begin
    Result:=TMenuItem.Create(Menu);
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
  if Designer=nil then Exit;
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
    Editor:=ComponentEditors.GetComponentEditor(C,Designer);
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
    Add(Root,'Cut',cmdCut,ShortCut(VK_X,[ssCtrl]),Designer.CanCopy);
    Add(Root,'Copy',cmdCopy,ShortCut(VK_C,[ssCtrl]),Designer.CanCopy);
  end;
  Add(Root,'Paste',cmdPaste,ShortCut(VK_V,[ssCtrl]),Designer.CanPaste);
  if CanChange then Add(Root,'Delete',cmdDelete,ShortCut(VK_DELETE,[]));
  Add(Root,'Select All',cmdAll,ShortCut(VK_A,[ssCtrl]),Length(Entries)>0);
  Add(Root,'-',0);

  if CanChange then Options:=Add(Root,'Component Tray',0) else Options:=Root;
  Choices('View',cmdView,Opt.View,['Icons','Small Icons','Details']);
  Choices('Sort by',cmdSort,Opt.Sort,['Creation Order','Name','Type','Type and Name']);
  Choices('Group by',cmdGroup,Opt.Group,['None','Type','Category','Package']);
  Choices('Dock',cmdEdge,Opt.Edge,['Bottom','Top','Left','Right']);
  Add(Options,'-',0);
  if Opt.Edge<2 then
    Add(Options,'Fit Height to Contents',cmdFit).Checked:=Opt.AutoHeight
  else Add(Options,'Reset Width',cmdFit);
  if Opt.Collapsed then Add(Options,'Expand Tray',cmdCollapse)
  else Add(Options,'Collapse Tray',cmdCollapse,0,Length(Entries)>0);
  Add(Options,'-',0);
  Add(Options,'Filter Component Palette',cmdFilter).Checked:=Opt.Filter;
  Add(Options,'Show Icons on Form',cmdIcons,ShortCut(VK_H,[ssCtrl])).Checked:=Opt.Icons;
end;

procedure Register;
begin
  if Manager=nil then Manager:=TManager.Create(Application);
end;

finalization
  FreeAndNil(Manager);
end.
