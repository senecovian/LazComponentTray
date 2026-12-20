program TrayModelTests;
{$mode objfpc}{$H+}{$C+}
uses Classes, SysUtils, Types, TrayModel;

var
  Items: TEntries;
  Target: TComponent;
  I,G,S: Integer;

function OrderKey(const E: TEntry): string;
begin
  Result:='';
  if G>0 then Result:=E.Data[G]+#1;
  if S>=2 then Result:=Result+E.Data[1]+#1;
  if S in [1,3] then Result:=Result+E.Data[0]+#1;
  Result:=Result+Format('%.4d',[E.Ordinal]);
end;

begin
  Items:=nil;
  Assert(NextRow(Items,0,True)=-1);
  Target:=TComponent.Create(nil);
  try
    SetLength(Items,512);
    for G:=0 to 3 do
      for S:=0 to 3 do
      begin
        for I:=0 to High(Items) do
        begin
          Items[I]:=Default(TEntry);
          Items[I].Ordinal:=I;
          Items[I].Data[0]:='item'+IntToStr(512-I);
          Items[I].Data[1]:='type'+IntToStr(I mod 7);
          Items[I].Data[2]:='category'+IntToStr(I mod 5);
          Items[I].Data[3]:='package'+IntToStr(I mod 3);
        end;
        Items[249].Comp:=Target;
        SortEntries(Items,G,S);
        for I:=1 to High(Items) do
          Assert(CompareText(OrderKey(Items[I-1]),OrderKey(Items[I]))<0);
        I:=IndexOfComponent(Items,Target);
        Assert(Items[I].Ordinal=249);
        Items[I].Comp:=nil;
        Assert(IndexOfComponent(Items,Target)=-1);
      end;
    SetLength(Items,4);
    Items[0].Box:=Rect(0,0,80,30);
    Items[1].Box:=Rect(90,0,160,30);
    Items[2].Box:=Rect(0,40,70,70);
    Items[3].Box:=Rect(80,40,160,70);
    Assert(NextRow(Items,1,True)=3);
    Assert(NextRow(Items,3,False)=1);
    Assert(NextRow(Items,0,False)=0);
    Items[3].Box.Top:=1000000000;
    Assert(NextRow(Items,1,True)=2);
    Assert(NextRow(Items,3,True)=3);
  finally
    Target.Free;
  end;
  WriteLn('All tray model tests passed');
end.
