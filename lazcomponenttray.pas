{ This file was automatically created by Lazarus. Do not edit!
  This source is only used to compile and install the package.
 }

unit LazComponentTray;

{$warn 5023 off : no warning about unused units}
interface

uses
  ComponentTrayReg, TrayModel, LazarusPackageIntf;

implementation

procedure Register;
begin
  RegisterUnit('ComponentTrayReg', @ComponentTrayReg.Register);
end;

initialization
  RegisterPackage('LazComponentTray', @Register);
end.
