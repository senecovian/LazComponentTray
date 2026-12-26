program TrayModelTests;
{$mode objfpc}{$H+}{$C+}
uses Classes, SysUtils, StrUtils, Types, TrayModel;

var
  Items: TEntries;
  Target: TComponent;
  I,G,S: Integer;
  Root: TComponent;

function Order: string;
var K: Integer;
begin
  Result:='';
  for K:=0 to Root.ComponentCount-1 do Result:=Result+Root.Components[K].Name;
end;

procedure Show(const Names: string);
var K,J: Integer;
    Old: TEntries;
begin
  Old:=Copy(Items);
  for K:=1 to Length(Names) do
    for J:=0 to High(Old) do
      if Old[J].Comp.Name=Names[K] then Items[K-1]:=Old[J];
end;

procedure Reset(const Picked: string);
var K: Integer;
begin
  Root.DestroyComponents;
  SetLength(Items,5);
  for K:=0 to 4 do
  begin
    Items[K]:=Default(TEntry);
    Items[K].Comp:=TComponent.Create(Root);
    Items[K].Comp.Name:=Chr(Ord('A')+K);
    Items[K].Data[1]:=IfThen(K<3,'x','y');
    Items[K].Selected:=Pos(Items[K].Comp.Name,Picked)>0;
  end;
end;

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
    SetLength(Items,3);
    Items[0].Box:=Rect(0,0,80,30);
    Items[1].Box:=Rect(90,0,160,30);
    Items[2].Box:=Rect(0,40,70,70);
    Assert(DropSlot(Items,Point(5,10),False)=0);
    Assert(DropSlot(Items,Point(60,10),False)=1);
    Assert(DropSlot(Items,Point(300,10),False)=2);
    Assert(DropSlot(Items,Point(60,50),False)=3);
    Assert(DropSlot(Items,Point(0,60),True)=3);
    Assert(DropSlot(Items,Point(0,5),True)=0);

    Items[0]:=Default(TEntry);
    Items[0].Data[0]:='OpenDialog1';
    Items[0].Data[1]:='TOpenDialog';
    Assert(Matches(Items[0],''));
    Assert(Matches(Items[0],' open '));
    Assert(Matches(Items[0],'topen'));
    Assert(not Matches(Items[0],'timer'));

    Assert(WordStart('open dialog',11)=5);
    Assert(WordStart('open dialog  ',13)=5);
    Assert(WordStart('open dialog',5)=0);
    Assert(WordStart('open dialog',7)=5);
    Assert(WordStart('timer',99)=0);
    Assert(WordStart('',0)=0);

    Assert(FreeSlot([],Size(100,100),Point(10,10),Point(40,40),20)=Point(10,10));
    Assert(FreeSlot([Point(10,10)],Size(100,100),Point(10,10),Point(40,40),20)=Point(50,10));
    Assert(FreeSlot([Point(15,15),Point(50,10)],Size(100,100),Point(10,10),Point(40,40),20)=Point(10,50));
    Assert(FreeSlot([Point(10,10),Point(50,10),Point(10,50),Point(50,50)],Size(100,100),Point(10,10),Point(40,40),20)=Point(10,10));
    Assert(FreeSlot([Point(10,10),Point(50,10),Point(10,50),Point(50,50),Point(10,10)],Size(100,100),Point(10,10),Point(40,40),20)=Point(50,10));
    Assert(FreeSlot([],Size(5,5),Point(10,10),Point(40,40),20)=Point(10,10));

    Root:=TComponent.Create(nil);
    try
      Reset('A');    Assert(MoveSelected(Items,3,0));  Assert(Order='BCADE');
      Reset('E');    Assert(MoveSelected(Items,0,0));  Assert(Order='EABCD');
      Reset('B');    Assert(MoveSelected(Items,5,0));  Assert(Order='ACDEB');
      Reset('AC');   Assert(MoveSelected(Items,4,0));  Assert(Order='BDACE');
      Reset('AC');   Assert(MoveSelected(Items,5,0));  Assert(Order='BDEAC');
      Reset('BD');   Assert(MoveSelected(Items,0,0));  Assert(Order='BDACE');
      Reset('B');    Assert(not MoveSelected(Items,1,0));
      Reset('B');    Assert(not MoveSelected(Items,2,0));
      Reset('');     Assert(not MoveSelected(Items,0,0));
      Reset('A');    Assert(ClampSlot(Items,5,1)=3);
      Assert(MoveSelected(Items,5,1)); Assert(Order='BCADE');
      Reset('E');    Assert(MoveSelected(Items,0,1));  Assert(Order='ABCED');
      Reset('AD');   Assert(ClampSlot(Items,0,1)=-1);  Assert(not MoveSelected(Items,0,1));
      Reset('B');    Assert(not DropMoves(Items,1,0));  Assert(not DropMoves(Items,2,0));
      Assert(DropMoves(Items,0,0));
      Reset('BC');   Assert(not DropMoves(Items,3,0));  Assert(DropMoves(Items,4,0));
      Reset('AC');   Assert(DropMoves(Items,1,0));
      Reset('A');    Show('EDCBA');
      Assert(ApplyDisplayOrder(Items,0));  Assert(Order='EDCBA');
      Assert(MoveSelected(Items,0,0));     Assert(Order='AEDCB');
      Reset('');     Assert(not ApplyDisplayOrder(Items,0));  Assert(Order='ABCDE');
      Reset('');     SetLength(Items,3);  Items[0].Comp:=Root.Components[4];
      Items[1].Comp:=Root.Components[2];  Items[2].Comp:=Root.Components[0];
      Assert(ApplyDisplayOrder(Items,0));  Assert(Order='EBCDA');
      Reset('');     Show('CBAED');
      Assert(ApplyDisplayOrder(Items,1));  Assert(Order='CBAED');
    finally
      Root.Free;
    end;
  finally
    Target.Free;
  end;
  WriteLn('All tray model tests passed');
end.
