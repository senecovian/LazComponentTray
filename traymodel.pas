unit TrayModel;

{$mode objfpc}{$H+}

interface

uses Classes, Types, Math;

type
  TEntry = record
    Comp: TComponent;
    Data: array[0..4] of string;
    Glyph16, Glyph24, Ordinal, GroupSize, LabelWidth: Integer;
    Selected: Boolean;
    Box: TRect;
  end;
  TEntries = array of TEntry;

function IndexOfComponent(const Items: TEntries; C: TComponent): Integer;
procedure SortEntries(var Items: TEntries; Group, Sort: Integer);
function NextRow(const Items: TEntries; Origin: Integer; Down: Boolean): Integer;
function Matches(const E: TEntry; const Text: string): Boolean;
function WordStart(const Text: UnicodeString; Caret: Integer): Integer;
function FreeSlot(const Taken: array of TPoint; const Area: TSize; const Origin,Step: TPoint; Icon: Integer): TPoint;
function DropSlot(const Items: TEntries; const P: TPoint; Rows: Boolean): Integer;
function ClampSlot(const Items: TEntries; Slot, Group: Integer): Integer;
function MoveSelected(const Items: TEntries; Slot, Group: Integer): Boolean;
function DropMoves(const Items: TEntries; Slot, Group: Integer): Boolean;
function ApplyDisplayOrder(const Items: TEntries; Group: Integer): Boolean;

implementation

uses SysUtils;

function IndexOfComponent(const Items: TEntries; C: TComponent): Integer;
var I: Integer;
begin
  if C<>nil then
    for I:=0 to High(Items) do
      if Items[I].Comp=C then Exit(I);
  Result:=-1;
end;

procedure SortEntries(var Items: TEntries; Group, Sort: Integer);

  function Compare(const A,B: TEntry): Integer;
  begin
    Result:=0;
    if Group>0 then Result:=CompareText(A.Data[Group],B.Data[Group]);
    if (Result=0) and (Sort>=2) then Result:=CompareText(A.Data[1],B.Data[1]);
    if (Result=0) and (Sort in [1,3]) then Result:=CompareText(A.Data[0],B.Data[0]);
    if Result=0 then Result:=A.Ordinal-B.Ordinal;
  end;

  procedure Partition(L,H: Integer);
  var I,J: Integer;
      Pivot,Temp: TEntry;
  begin
    I:=L;
    J:=H;
    Pivot:=Items[L+(H-L) div 2];
    repeat
      while Compare(Items[I],Pivot)<0 do Inc(I);
      while Compare(Items[J],Pivot)>0 do Dec(J);
      if I<=J then
      begin
        Temp:=Items[I];
        Items[I]:=Items[J];
        Items[J]:=Temp;
        Inc(I);
        Dec(J);
      end;
    until I>J;
    if L<J then Partition(L,J);
    if I<H then Partition(I,H);
  end;

begin
  if (Length(Items)>1) and ((Group<>0) or (Sort<>0)) then
    Partition(0,High(Items));
end;

function Matches(const E: TEntry; const Text: string): Boolean;
var S: string;
begin
  S:=LowerCase(Trim(Text));
  Result:=(S='') or (Pos(S,LowerCase(E.Data[0]))>0) or
    (Pos(S,LowerCase(E.Data[1]))>0);
end;

function WordStart(const Text: UnicodeString; Caret: Integer): Integer;
begin
  Result:=Caret;
  if Result>Length(Text) then Result:=Length(Text);
  while (Result>0) and (Text[Result]<=' ') do Dec(Result);
  while (Result>0) and (Text[Result]>' ') do Dec(Result);
end;

function FreeSlot(const Taken: array of TPoint; const Area: TSize; const Origin,Step: TPoint; Icon: Integer): TPoint;
var Column,Row,I,Used,Least: Integer;
    P: TPoint;
begin
  Result:=Origin;
  Least:=MaxInt;
  for Row:=0 to Max(0,(Area.cy-Origin.Y-Icon) div Step.Y) do
    for Column:=0 to Max(0,(Area.cx-Origin.X-Icon) div Step.X) do
    begin
      P:=Point(Origin.X+Column*Step.X,Origin.Y+Row*Step.Y);
      Used:=0;
      for I:=0 to High(Taken) do
        if (Abs(Taken[I].X-P.X)<Icon) and (Abs(Taken[I].Y-P.Y)<Icon) then Inc(Used);
      if Used<Least then
      begin
        Least:=Used;
        Result:=P;
        if Used=0 then Exit;
      end;
    end;
end;

function DropSlot(const Items: TEntries; const P: TPoint; Rows: Boolean): Integer;
var I: Integer;
    B: TRect;
begin
  for I:=0 to High(Items) do
  begin
    B:=Items[I].Box;
    if Rows then
    begin
      if P.Y<(B.Top+B.Bottom) div 2 then Exit(I);
    end
    else if (P.Y<B.Top) or ((P.Y<B.Bottom) and (P.X<(B.Left+B.Right) div 2)) then
      Exit(I);
  end;
  Result:=Length(Items);
end;

function ClampSlot(const Items: TEntries; Slot, Group: Integer): Integer;
var I,First,Last: Integer;
    Key: string;
begin
  First:=-1;
  for I:=0 to High(Items) do
    if Items[I].Selected then
    begin
      if First<0 then First:=I
      else if (Group>0) and
        (CompareText(Items[I].Data[Group],Items[First].Data[Group])<>0) then Exit(-1);
    end;
  if First<0 then Exit(-1);
  if Slot<0 then Slot:=0;
  if Slot>Length(Items) then Slot:=Length(Items);
  if Group=0 then Exit(Slot);
  Key:=Items[First].Data[Group];
  Last:=First;
  while (First>0) and (CompareText(Items[First-1].Data[Group],Key)=0) do Dec(First);
  while (Last<High(Items)) and (CompareText(Items[Last+1].Data[Group],Key)=0) do Inc(Last);
  if Slot<First then Slot:=First;
  if Slot>Last+1 then Slot:=Last+1;
  Result:=Slot;
end;

function MoveSelected(const Items: TEntries; Slot, Group: Integer): Boolean;
var I,First,Old: Integer;
    Anchor,Previous,C: TComponent;

  function Stays(Index: Integer): Boolean;
  begin
    Result:=not Items[Index].Selected and ((Group=0) or
      (CompareText(Items[Index].Data[Group],Items[First].Data[Group])=0));
  end;

begin
  Result:=False;
  Slot:=ClampSlot(Items,Slot,Group);
  if Slot<0 then Exit;
  First:=0;
  while not Items[First].Selected do Inc(First);
  Anchor:=nil;
  Previous:=nil;
  for I:=Slot to High(Items) do
    if Stays(I) then
    begin
      Anchor:=Items[I].Comp;
      Break;
    end;
  if Anchor=nil then
    for I:=Slot-1 downto 0 do
      if Stays(I) then
      begin
        Previous:=Items[I].Comp;
        Break;
      end;
  if (Anchor=nil) and (Previous=nil) then Exit;
  for I:=0 to High(Items) do
  begin
    if not Items[I].Selected then Continue;
    C:=Items[I].Comp;
    Old:=C.ComponentIndex;
    if Anchor<>nil then
    begin
      if Old<Anchor.ComponentIndex then C.ComponentIndex:=Anchor.ComponentIndex-1
      else C.ComponentIndex:=Anchor.ComponentIndex;
    end
    else
    begin
      if Old<Previous.ComponentIndex then C.ComponentIndex:=Previous.ComponentIndex
      else C.ComponentIndex:=Previous.ComponentIndex+1;
      Previous:=C;
    end;
    if C.ComponentIndex<>Old then Result:=True;
  end;
end;

function DropMoves(const Items: TEntries; Slot, Group: Integer): Boolean;
var I,First,Last,Count: Integer;
begin
  Slot:=ClampSlot(Items,Slot,Group);
  if Slot<0 then Exit(False);
  First:=-1;
  Last:=-1;
  Count:=0;
  for I:=0 to High(Items) do
    if Items[I].Selected then
    begin
      if First<0 then First:=I;
      Last:=I;
      Inc(Count);
    end;
  Result:=(Count<>Last-First+1) or (Slot<First) or (Slot>Last+1);
end;

function ApplyDisplayOrder(const Items: TEntries; Group: Integer): Boolean;
var Root: TComponent;
    Target: array of TComponent;
    Used: array of Boolean;
    I,J,K: Integer;
    Key: string;

  function KeyOf(Index: Integer): string;
  begin
    if Group>0 then Result:=LowerCase(Items[Index].Data[Group])
    else Result:='';
  end;

begin
  Result:=False;
  if Length(Items)<2 then Exit;
  Root:=Items[0].Comp.Owner;
  Target:=nil;
  SetLength(Target,Root.ComponentCount);
  Used:=nil;
  SetLength(Used,Length(Items));
  for I:=0 to Root.ComponentCount-1 do
  begin
    Target[I]:=Root.Components[I];
    J:=IndexOfComponent(Items,Target[I]);
    if J<0 then Continue;
    Key:=KeyOf(J);
    for K:=0 to High(Items) do
      if not Used[K] and (KeyOf(K)=Key) then
      begin
        Used[K]:=True;
        Target[I]:=Items[K].Comp;
        Break;
      end;
  end;
  for I:=0 to High(Target) do
    if Target[I].ComponentIndex<>I then
    begin
      Target[I].ComponentIndex:=I;
      Result:=True;
    end;
end;

function NextRow(const Items: TEntries; Origin: Integer; Down: Boolean): Integer;
var I: Integer;
    DX,DY,BestX,BestY: Int64;
    B: TRect;
begin
  if (Origin<0) or (Origin>High(Items)) then Exit(-1);
  Result:=Origin;
  B:=Items[Origin].Box;
  BestX:=High(Int64);
  BestY:=High(Int64);
  for I:=0 to High(Items) do
  begin
    DY:=Int64(Items[I].Box.Top)-B.Top;
    if not Down then DY:=-DY;
    if DY<=0 then Continue;
    DX:=Abs(Int64(Items[I].Box.Left)-B.Left);
    if (DY<BestY) or ((DY=BestY) and (DX<BestX)) then
    begin
      BestY:=DY;
      BestX:=DX;
      Result:=I;
    end;
  end;
end;

end.
