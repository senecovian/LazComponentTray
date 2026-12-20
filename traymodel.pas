unit TrayModel;

{$mode objfpc}{$H+}

interface

uses Classes, Types;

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
