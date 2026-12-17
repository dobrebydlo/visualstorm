#!/usr/bin/env python3
"""Packs extension/src into extension/visualstorm.vsix. Run it after every change in src, then commit both.

The same sources always give the same file.
"""
import json
import pathlib
import zipfile
from xml.sax.saxutils import quoteattr, escape

here = pathlib.Path(__file__).resolve().parent
src = here / "src"
manifest = json.loads((src / "package.json").read_text(encoding="utf-8"))

vsixmanifest = f"""<?xml version="1.0" encoding="utf-8"?>
<PackageManifest Version="2.0.0" xmlns="http://schemas.microsoft.com/developer/vsx-schema/2011">
  <Metadata>
    <Identity Language="en-US" Id={quoteattr(manifest["name"])} Version={quoteattr(manifest["version"])} Publisher={quoteattr(manifest["publisher"])} />
    <DisplayName>{escape(manifest["displayName"])}</DisplayName>
    <Description>{escape(manifest["description"])}</Description>
    <Properties>
      <Property Id="Microsoft.VisualStudio.Code.Engine" Value={quoteattr(manifest["engines"]["vscode"])} />
      <Property Id="Microsoft.VisualStudio.Code.ExtensionKind" Value="workspace" />
    </Properties>
  </Metadata>
  <Installation><InstallationTarget Id="Microsoft.VisualStudio.Code" /></Installation>
  <Dependencies />
  <Assets>
    <Asset Type="Microsoft.VisualStudio.Code.Manifest" Path="extension/package.json" Addressable="true" />
  </Assets>
</PackageManifest>
"""
content_types = """<?xml version="1.0" encoding="utf-8"?>
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
  <Default Extension=".json" ContentType="application/json" />
  <Default Extension=".js" ContentType="application/javascript" />
  <Default Extension=".txt" ContentType="text/plain" />
  <Default Extension=".vsixmanifest" ContentType="text/xml" />
</Types>
"""

files = {"extension.vsixmanifest": vsixmanifest, "[Content_Types].xml": content_types}
for path in sorted(src.iterdir()):
    files[f"extension/{path.name}"] = path.read_text(encoding="utf-8")

with zipfile.ZipFile(here / "visualstorm.vsix", "w") as vsix:
    for name, text in files.items():
        info = zipfile.ZipInfo(name, (2020, 1, 1, 0, 0, 0))
        info.external_attr = 0o644 << 16
        vsix.writestr(info, text)  # stored, not compressed: zlib versions compress differently
print("extension/visualstorm.vsix", manifest["version"])
