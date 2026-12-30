#!/usr/bin/env python3
"""Generate a deterministic, dependency-free Xcode project from the checked-in Swift sources."""
from pathlib import Path
from hashlib import sha256
import json

root = Path(__file__).resolve().parents[1]
project = root / "LBGastro.xcodeproj"
project.mkdir(exist_ok=True)
def ident(name): return sha256(name.encode()).hexdigest()[:24].upper()
objects = {}
def obj(object_name, isa, **values):
    key=ident(object_name); objects[key]={"isa":isa, **values}; return key
def refs_for(folder,pattern):
    return sorted((root/folder).rglob(pattern))
appfiles=refs_for("LBGastro","*.swift")
testfiles=refs_for("Tests","*.swift")
def file(p, typ, absolute=False):
    relative=str(p.relative_to(root))
    return obj("file:"+relative,"PBXFileReference",lastKnownFileType=typ,path=relative,sourceTree="<group>")
apprefs=[file(p,"sourcecode.swift") for p in appfiles]
testrefs=[file(p,"sourcecode.swift") for p in testfiles]
resources=[file(root/"LBGastro/Assets.xcassets","folder.assetcatalog"),file(root/"LBGastro/GoogleService-Info.plist","text.plist.xml"),file(root/"LBGastro/PrivacyInfo.xcprivacy","text.xml")]
extras=[file(root/"LBGastro/Info.plist","text.plist.xml"),file(root/"LBGastro/LBGastro.entitlements","text.plist.entitlements")]
app_product=obj("app_product","PBXFileReference",explicitFileType="wrapper.application",includeInIndex=0,path="LBGastro.app",sourceTree="BUILT_PRODUCTS_DIR")
test_product=obj("test_product","PBXFileReference",explicitFileType="wrapper.cfbundle",includeInIndex=0,path="LBGastroTests.xctest",sourceTree="BUILT_PRODUCTS_DIR")
products=obj("products","PBXGroup",children=[app_product,test_product],name="Products",sourceTree="<group>")
main=obj("main","PBXGroup",children=apprefs+testrefs+resources+extras+[products],sourceTree="<group>")
package=obj("firebase","XCRemoteSwiftPackageReference",repositoryURL="https://github.com/firebase/firebase-ios-sdk.git",requirement={"kind":"exactVersion","version":"11.15.0"})
firebase=[obj("package:"+p,"XCSwiftPackageProductDependency",package=package,productName=p) for p in ("FirebaseCore","FirebaseMessaging")]
def phase(name,isa,files,product=False):
    b=[obj(name+":"+ref,"PBXBuildFile",**({"productRef":ref} if product else {"fileRef":ref})) for ref in files]
    return obj(name,isa,buildActionMask=2147483647,files=b,runOnlyForDeploymentPostprocessing=0)
sources=phase("app_sources","PBXSourcesBuildPhase",apprefs)
frameworks=phase("app_frameworks","PBXFrameworksBuildPhase",firebase,True)
resource_phase=phase("app_resources","PBXResourcesBuildPhase",resources)
test_sources=phase("test_sources","PBXSourcesBuildPhase",testrefs)
test_frameworks=phase("test_frameworks","PBXFrameworksBuildPhase",[])
test_resources=phase("test_resources","PBXResourcesBuildPhase",[])
base={"IPHONEOS_DEPLOYMENT_TARGET":"15.0","SDKROOT":"iphoneos","SWIFT_VERSION":"5.0","CLANG_ENABLE_MODULES":"YES","SWIFT_STRICT_CONCURRENCY":"minimal","ENABLE_USER_SCRIPT_SANDBOXING":"YES"}
app={"PRODUCT_NAME":"LBGastro","PRODUCT_BUNDLE_IDENTIFIER":"com.lbcodeworks.lbgastro","MARKETING_VERSION":"0.11.0","CURRENT_PROJECT_VERSION":"15","INFOPLIST_FILE":"LBGastro/Info.plist","GENERATE_INFOPLIST_FILE":"NO","CODE_SIGN_ENTITLEMENTS":"LBGastro/LBGastro.entitlements","CODE_SIGN_STYLE":"Automatic","ASSETCATALOG_COMPILER_APPICON_NAME":"AppIcon","TARGETED_DEVICE_FAMILY":"1,2","LD_RUNPATH_SEARCH_PATHS":["$(inherited)","@executable_path/Frameworks"],"OTHER_LDFLAGS":["$(inherited)","-ObjC"],"SUPPORTS_MACCATALYST":"NO"}
tests={"PRODUCT_NAME":"LBGastroTests","PRODUCT_BUNDLE_IDENTIFIER":"com.lbcodeworks.lbgastro.tests","GENERATE_INFOPLIST_FILE":"YES","TEST_HOST":"$(BUILT_PRODUCTS_DIR)/LBGastro.app/LBGastro","BUNDLE_LOADER":"$(TEST_HOST)","CODE_SIGN_STYLE":"Automatic","TARGETED_DEVICE_FAMILY":"1,2","LD_RUNPATH_SEARCH_PATHS":["$(inherited)","@executable_path/Frameworks","@loader_path/Frameworks"]}
def configs(name,settings, app_target=False):
    ids=[]
    for config in ("Debug","Release"):
        s=dict(settings)
        if config=="Debug": s.update({"SWIFT_OPTIMIZATION_LEVEL":"-Onone","ENABLE_TESTABILITY":"YES","DEBUG_INFORMATION_FORMAT":"dwarf","SWIFT_ACTIVE_COMPILATION_CONDITIONS":"DEBUG"})
        else:s.update({"SWIFT_OPTIMIZATION_LEVEL":"-O","DEBUG_INFORMATION_FORMAT":"dwarf-with-dsym"})
        if app_target:s["APS_ENVIRONMENT"]="development" if config=="Debug" else "production"
        ids.append(obj(name+"_"+config,"XCBuildConfiguration",buildSettings=s,name=config))
    return obj(name+"_configs","XCConfigurationList",buildConfigurations=ids,defaultConfigurationIsVisible=0,defaultConfigurationName="Release")
app_target=obj("app_target","PBXNativeTarget",buildConfigurationList=configs("app",app,True),buildPhases=[sources,frameworks,resource_phase],buildRules=[],dependencies=[],name="LBGastro",packageProductDependencies=firebase,productName="LBGastro",productReference=app_product,productType="com.apple.product-type.application")
proxy=obj("proxy","PBXContainerItemProxy",containerPortal=ident("project"),proxyType=1,remoteGlobalIDString=app_target,remoteInfo="LBGastro")
dependency=obj("test_dep","PBXTargetDependency",target=app_target,targetProxy=proxy)
test_target=obj("test_target","PBXNativeTarget",buildConfigurationList=configs("tests",tests),buildPhases=[test_sources,test_frameworks,test_resources],buildRules=[],dependencies=[dependency],name="LBGastroTests",productName="LBGastroTests",productReference=test_product,productType="com.apple.product-type.bundle.unit-test")
top=obj("project","PBXProject",attributes={"LastSwiftUpdateCheck":"1600","LastUpgradeCheck":"1600","TargetAttributes":{app_target:{"CreatedOnToolsVersion":"16.0","SystemCapabilities":{"com.apple.Push":{"enabled":1}}},test_target:{"CreatedOnToolsVersion":"16.0","TestTargetID":app_target}}},buildConfigurationList=configs("project",base),compatibilityVersion="Xcode 14.0",developmentRegion="es",hasScannedForEncodings=0,knownRegions=["es","en","Base"],mainGroup=main,packageReferences=[package],productRefGroup=products,projectDirPath="",projectRoot="",targets=[app_target,test_target])
def render(v,depth=0):
    if isinstance(v,str): return json.dumps(v,ensure_ascii=False)
    if isinstance(v,int): return str(v)
    if isinstance(v,list):
        return "(\n"+"".join("\t"*(depth+1)+render(x,depth+1)+",\n" for x in v)+"\t"*depth+")"
    if isinstance(v,dict):
        return "{\n"+"".join("\t"*(depth+1)+render(k)+" = "+render(x,depth+1)+";\n" for k,x in v.items())+"\t"*depth+"}"
    raise TypeError(v)
(project/"project.pbxproj").write_text("// !$*UTF8*$!\n"+render({"archiveVersion":1,"classes":{},"objectVersion":56,"objects":objects,"rootObject":top})+"\n")
schemes=project/"xcshareddata/xcschemes"; schemes.mkdir(parents=True,exist_ok=True)
appref=f'<BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{app_target}" BuildableName="LBGastro.app" BlueprintName="LBGastro" ReferencedContainer="container:LBGastro.xcodeproj"/>'
testref=f'<BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{test_target}" BuildableName="LBGastroTests.xctest" BlueprintName="LBGastroTests" ReferencedContainer="container:LBGastro.xcodeproj"/>'
(schemes/"LBGastro.xcscheme").write_text(f'''<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion="1600" version="1.7">
  <BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES"><BuildActionEntries>
    <BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="YES" buildForArchiving="YES" buildForAnalyzing="YES">{appref}</BuildActionEntry>
    <BuildActionEntry buildForTesting="YES" buildForRunning="NO" buildForProfiling="NO" buildForArchiving="NO" buildForAnalyzing="YES">{testref}</BuildActionEntry>
  </BuildActionEntries></BuildAction>
  <TestAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.DebuggerFoundation.Launcher.LLDB" shouldUseLaunchSchemeArgsEnv="YES">
    <Testables><TestableReference skipped="NO">{testref}</TestableReference></Testables>
  </TestAction>
  <LaunchAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.DebuggerFoundation.Launcher.LLDB" launchStyle="0" useCustomWorkingDirectory="NO" ignoresPersistentStateOnLaunch="NO" debugDocumentVersioning="YES" allowLocationSimulation="YES"><BuildableProductRunnable runnableDebuggingMode="0">{appref}</BuildableProductRunnable></LaunchAction>
  <ProfileAction buildConfiguration="Release" shouldUseLaunchSchemeArgsEnv="YES"><BuildableProductRunnable runnableDebuggingMode="0">{appref}</BuildableProductRunnable></ProfileAction>
  <AnalyzeAction buildConfiguration="Debug"/><ArchiveAction buildConfiguration="Release" revealArchiveInOrganizer="YES"/>
</Scheme>''')
print(f"Xcode project: {len(appfiles)} Swift sources, {len(testfiles)} test files, {len(objects)} objects")
