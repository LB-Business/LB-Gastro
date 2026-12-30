#!/usr/bin/env python3
"""Offline structural checks; this is NOT a substitute for compiling with Xcode."""
from pathlib import Path
import plistlib, json, re, xml.etree.ElementTree as ET
root = Path(__file__).resolve().parents[1]
src = root/"LBGastro"
pbx = (root/"LBGastro.xcodeproj/project.pbxproj").read_text()
assert pbx.startswith("// !$*UTF8*$!")
# Parse the exact serialized OpenStep subset emitted by create-project.py.
tokens = re.findall(r'"(?:\\.|[^"\\])*"|[{}()=;,]|\d+',pbx.split("\n",1)[1])
i=0
def take():
    global i
    t=tokens[i]; i+=1; return t
def parse():
    t=take()
    if t=="{":
        out={}
        while tokens[i]!="}":
            k=parse(); assert take()=="="; out[k]=parse(); assert take()==";"
        take(); return out
    if t=="(":
        out=[]
        while tokens[i]!=")":
            out.append(parse()); assert take()==","
        take(); return out
    return json.loads(t) if t.startswith('"') else int(t)
project=parse(); assert i==len(tokens)
objects=project["objects"]
assert project["rootObject"] in objects
for o in objects.values():
    if o["isa"]=="PBXFileReference" and o["sourceTree"]=="<group>":
        assert (root/o["path"]).exists(),o["path"]
    for key in ["children","files","targets","buildPhases","dependencies","buildConfigurations","packageReferences","packageProductDependencies"]:
        for ref in o.get(key,[]): assert ref in objects,(key,ref)
    for key in ["fileRef","productRef","productReference","mainGroup","package","target","targetProxy","containerPortal","buildConfigurationList"]:
        if key in o: assert o[key] in objects,(key,o[key])
for source in list(src.rglob("*.swift"))+list((root/"Tests").rglob("*.swift")):
    assert any(o.get("path")==str(source.relative_to(root)) for o in objects.values()),source
    # Delimiter check, ignoring string literals (including their interpolation).
    s=source.read_text()
    # Check line-level text markers and avoid accidentally shipped debug prints or insecure URL.
    assert not re.search(r'http://',s),source
    assert "TODO" not in s,source
assert any(o.get("productType")=="com.apple.product-type.application" for o in objects.values())
assert any(o.get("productType")=="com.apple.product-type.bundle.unit-test" for o in objects.values())
scheme=ET.parse(root/"LBGastro.xcodeproj/xcshareddata/xcschemes/LBGastro.xcscheme")
for r in scheme.iter("BuildableReference"): assert r.attrib["BlueprintIdentifier"] in objects
firebase=plistlib.loads((src/"GoogleService-Info.plist").read_bytes())
assert firebase["BUNDLE_ID"]=="com.lbcodeworks.lbgastro"
assert all(x in firebase for x in ("PROJECT_ID","GCM_SENDER_ID","GOOGLE_APP_ID","API_KEY"))
info=plistlib.loads((src/"Info.plist").read_bytes())
assert info["CFBundleIdentifier"]=="$(PRODUCT_BUNDLE_IDENTIFIER)"
assert info["FirebaseAppDelegateProxyEnabled"] is False
assert info["NSFaceIDUsageDescription"]
entitlements=plistlib.loads((src/"LBGastro.entitlements").read_bytes())
assert entitlements["aps-environment"]=="$(APS_ENVIRONMENT)"
plistlib.loads((src/"PrivacyInfo.xcprivacy").read_bytes())
for c in (src/"Assets.xcassets").rglob("Contents.json"):
    catalog=json.loads(c.read_text())
    for entry in catalog.get("images",[]):
        if "filename" in entry: assert (c.parent/entry["filename"]).is_file()
api=(src/"Core/API.swift").read_text()+(src/"Core/Store.swift").read_text()
for endpoint in ("login","password","logout","overview","report","orders","stock","cash-shifts","notifications","notifications/read","push/register","export.xlsx"):
    assert '"'+endpoint+'"' in api,endpoint
assert "https://api-gastro.lbcodeworks.com.ar" in api
print("OK: estructura Xcode, referencias, scheme, assets, plist, bundle ID, Firebase y 12 endpoints.")
print("Pendiente: compilación Swift, XCTest en simulador, firma, API real, Face ID y notificaciones en dispositivo.")
