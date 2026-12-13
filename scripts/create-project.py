"""Generate a dependency-free, iPhone-first Xcode project for director."""
from pathlib import Path
import hashlib
import json

root = Path(__file__).resolve().parents[1]
objects = {}
def uid(name):
    return hashlib.sha1(name.encode()).hexdigest()[:24].upper()
def add(name, value):
    objects[uid(name)] = value
    return uid(name)
def array(values):
    return '(' + ', '.join(values) + ',)'
def settings(values):
    return '{ ' + ' '.join(f'{k} = {v};' for k, v in values.items()) + ' }'
def quote(value):
    return json.dumps(str(value))

project = uid('project')
app = uid('app-target')
tests = uid('test-target')
ui = uid('ui-target')
swift_files = sorted((root/'Director').rglob('*.swift'))
references = []
feature_references = {}
buildfiles = []
for file in swift_files:
    reference = add('file-'+str(file.relative_to(root/'Director')), f'{{isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = {quote(file.name)}; sourceTree = "<group>";}}')
    feature_references.setdefault(file.relative_to(root/'Director').parent, []).append(reference)
    buildfiles.append(add('build-'+str(file.relative_to(root/'Director')), f'{{isa = PBXBuildFile; fileRef = {reference};}}'))
resource_builds = []
for name, kind in [('Info.plist','text.plist.xml'), ('Assets.xcassets','folder.assetcatalog'), ('Director.entitlements','text.plist.xml'), ('Resources/CinemaCatalog.json','text.json'), ('Resources/PrivacyInfo.xcprivacy','text.xml'), ('Resources/Localizable.xcstrings','text.json.xcstrings'), ('Resources/InfoPlist.xcstrings','text.json.xcstrings'), ('Resources/AppConfiguration.plist','text.plist.xml')]:
    reference = add('file-'+name, f'{{isa = PBXFileReference; lastKnownFileType = {kind}; path = {quote(Path(name).name)}; sourceTree = "<group>";}}')
    feature_references.setdefault(Path(name).parent, []).append(reference)
    if name not in ('Info.plist', 'Director.entitlements'):
        resource_builds.append(add('build-'+name, f'{{isa = PBXBuildFile; fileRef = {reference};}}'))
test_refs=[]
test_builds=[]
for file in sorted((root/'DirectorTests').glob('*.swift')):
    test_ref=add('test-file-'+file.name, f'{{isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = {quote(file.name)}; sourceTree = "<group>";}}')
    test_refs.append(test_ref)
    test_builds.append(add('test-build-'+file.name,f'{{isa = PBXBuildFile; fileRef = {test_ref};}}'))
ui_ref = add('ui-file', '{isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = DirectorUITests.swift; sourceTree = "<group>";}')
ui_build = add('ui-build', f'{{isa = PBXBuildFile; fileRef = {ui_ref};}}')
ui_product = add('ui-product', '{isa = PBXFileReference; explicitFileType = wrapper.cfbundle; includeInIndex = 0; path = DirectorUITests.xctest; sourceTree = BUILT_PRODUCTS_DIR;}')
ui_group = add('ui-group', f'{{isa = PBXGroup; children = {array([ui_ref])}; path = DirectorUITests; sourceTree = "<group>";}}')
# Widget extension: light, moon and quick-tool widgets and the golden hour Live
# Activity. It compiles its own files plus the app's local astronomy, light
# wording, deep links and colour helpers; no data is shared.
widget = uid('widget-target')
widget_shared = ['Sun/Astronomy.swift', 'Sun/Moon.swift', 'Sun/DayPlan.swift', 'Sun/GoldenHour.swift', 'Design/Theme.swift', 'App/HomeLight.swift', 'App/DirectorDeepLink.swift']
widget_refs = []
widget_builds = []
for file in sorted((root/'DirectorWidgets').glob('*.swift')):
    ref = add('widget-file-'+file.name, f'{{isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = {quote(file.name)}; sourceTree = "<group>";}}')
    widget_refs.append(ref)
    widget_builds.append(add('widget-build-'+file.name, f'{{isa = PBXBuildFile; fileRef = {ref};}}'))
for name in widget_shared:
    widget_builds.append(add('widget-shared-build-'+name, f'{{isa = PBXBuildFile; fileRef = {uid("file-"+name)};}}'))
widget_plist = add('widget-file-Info.plist', '{isa = PBXFileReference; lastKnownFileType = text.plist.xml; path = Info.plist; sourceTree = "<group>";}')
widget_group = add('widget-group', f'{{isa = PBXGroup; children = {array(widget_refs+[widget_plist])}; path = DirectorWidgets; sourceTree = "<group>";}}')
widget_product = add('widget-product', '{isa = PBXFileReference; explicitFileType = "wrapper.app-extension"; includeInIndex = 0; path = DirectorWidgets.appex; sourceTree = BUILT_PRODUCTS_DIR;}')
widget_strings = add('widget-build-Localizable', f'{{isa = PBXBuildFile; fileRef = {uid("file-Resources/Localizable.xcstrings")};}}')
widget_sources = add('widget-sources', f'{{isa = PBXSourcesBuildPhase; buildActionMask = 2147483647; files = {array(widget_builds)}; runOnlyForDeploymentPostprocessing = 0;}}')
widget_resources = add('widget-resources', f'{{isa = PBXResourcesBuildPhase; buildActionMask = 2147483647; files = {array([widget_strings])}; runOnlyForDeploymentPostprocessing = 0;}}')
widget_frameworks = add('widget-frameworks', '{isa = PBXFrameworksBuildPhase; buildActionMask = 2147483647; files = (); runOnlyForDeploymentPostprocessing = 0;}')
widget_embed_file = add('widget-embed-file', f'{{isa = PBXBuildFile; fileRef = {widget_product}; settings = {{ATTRIBUTES = (RemoveHeadersOnCopy, ); }}; }}')
widget_embed = add('widget-embed', f'{{isa = PBXCopyFilesBuildPhase; buildActionMask = 2147483647; dstPath = ""; dstSubfolderSpec = 13; files = {array([widget_embed_file])}; name = "Embed Foundation Extensions"; runOnlyForDeploymentPostprocessing = 0;}}')
widget_proxy = add('widget-proxy', f'{{isa = PBXContainerItemProxy; containerPortal = {project}; proxyType = 1; remoteGlobalIDString = {widget}; remoteInfo = DirectorWidgets;}}')
widget_dependency = add('widget-dependency', f'{{isa = PBXTargetDependency; target = {widget}; targetProxy = {widget_proxy};}}')
# Widget render tests: a hostless test bundle that compiles the widget views (all
# widget files except the @main bundle) with the same shared app files, and draws
# every family in each rendering mode. Test-only; nothing here ships.
widget_tests = uid('widget-test-target')
widget_test_refs = []
widget_test_builds = []
for file in sorted((root/'DirectorWidgetTests').glob('*.swift')):
    ref = add('widget-test-file-'+file.name, f'{{isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = {quote(file.name)}; sourceTree = "<group>";}}')
    widget_test_refs.append(ref)
    widget_test_builds.append(add('widget-test-build-'+file.name, f'{{isa = PBXBuildFile; fileRef = {ref};}}'))
for file in sorted((root/'DirectorWidgets').glob('*.swift')):
    if file.name != 'DirectorWidgetsBundle.swift':
        widget_test_builds.append(add('widget-test-widget-build-'+file.name, f'{{isa = PBXBuildFile; fileRef = {uid("widget-file-"+file.name)};}}'))
for name in widget_shared:
    widget_test_builds.append(add('widget-test-shared-build-'+name, f'{{isa = PBXBuildFile; fileRef = {uid("file-"+name)};}}'))
widget_test_group = add('widget-test-group', f'{{isa = PBXGroup; children = {array(widget_test_refs)}; path = DirectorWidgetTests; sourceTree = "<group>";}}')
widget_test_product = add('widget-test-product', '{isa = PBXFileReference; explicitFileType = wrapper.cfbundle; includeInIndex = 0; path = DirectorWidgetTests.xctest; sourceTree = BUILT_PRODUCTS_DIR;}')
widget_test_sources = add('widget-test-sources', f'{{isa = PBXSourcesBuildPhase; buildActionMask = 2147483647; files = {array(widget_test_builds)}; runOnlyForDeploymentPostprocessing = 0;}}')
widget_test_frameworks = add('widget-test-frameworks', '{isa = PBXFrameworksBuildPhase; buildActionMask = 2147483647; files = (); runOnlyForDeploymentPostprocessing = 0;}')
app_product = add('app-product', '{isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = Director.app; sourceTree = BUILT_PRODUCTS_DIR;}')
test_product = add('test-product', '{isa = PBXFileReference; explicitFileType = wrapper.cfbundle; includeInIndex = 0; path = DirectorTests.xctest; sourceTree = BUILT_PRODUCTS_DIR;}')
def feature_group(path):
    children = list(feature_references.get(path, []))
    directories = sorted({part for folder in feature_references for part in folder.parents if part.parent == path and part != path} | {folder for folder in feature_references if folder.parent == path and folder != path})
    children.extend(feature_group(child) for child in directories)
    name = 'Director' if path == Path('.') else path.name
    return add('feature-group-'+str(path), f'{{isa = PBXGroup; children = {array(children)}; path = {quote(name)}; sourceTree = "<group>";}}')
app_group = feature_group(Path('.'))
test_group = add('test-group', f'{{isa = PBXGroup; children = {array(test_refs)}; path = DirectorTests; sourceTree = "<group>";}}')
products_group = add('products-group', f'{{isa = PBXGroup; children = {array([app_product,test_product,ui_product,widget_product,widget_test_product])}; name = Products; sourceTree = "<group>";}}')
storekit_ref = add('storekit-test-file', '{isa = PBXFileReference; lastKnownFileType = text; path = Director.storekit; sourceTree = SOURCE_ROOT;}')
main_group = add('main-group', f'{{isa = PBXGroup; children = {array([app_group,test_group,ui_group,widget_group,widget_test_group,storekit_ref,products_group])}; sourceTree = "<group>";}}')
app_sources = add('app-sources', f'{{isa = PBXSourcesBuildPhase; buildActionMask = 2147483647; files = {array(buildfiles)}; runOnlyForDeploymentPostprocessing = 0;}}')
app_resources = add('app-resources', f'{{isa = PBXResourcesBuildPhase; buildActionMask = 2147483647; files = {array(resource_builds)}; runOnlyForDeploymentPostprocessing = 0;}}')
app_frameworks = add('app-frameworks', '{isa = PBXFrameworksBuildPhase; buildActionMask = 2147483647; files = (); runOnlyForDeploymentPostprocessing = 0;}')
test_sources = add('test-sources', f'{{isa = PBXSourcesBuildPhase; buildActionMask = 2147483647; files = {array(test_builds)}; runOnlyForDeploymentPostprocessing = 0;}}')
storekit_ref = add('storekit-test-file', '{isa = PBXFileReference; lastKnownFileType = text; path = Director.storekit; sourceTree = SOURCE_ROOT;}')
storekit_build = add('storekit-test-build', f'{{isa = PBXBuildFile; fileRef = {storekit_ref};}}')
test_resources = add('test-resources', f'{{isa = PBXResourcesBuildPhase; buildActionMask = 2147483647; files = {array([storekit_build])}; runOnlyForDeploymentPostprocessing = 0;}}')
test_frameworks = add('test-frameworks', '{isa = PBXFrameworksBuildPhase; buildActionMask = 2147483647; files = (); runOnlyForDeploymentPostprocessing = 0;}')
proxy = add('test-proxy', f'{{isa = PBXContainerItemProxy; containerPortal = {project}; proxyType = 1; remoteGlobalIDString = {app}; remoteInfo = Director;}}')
dependency = add('test-dependency', f'{{isa = PBXTargetDependency; target = {app}; targetProxy = {proxy};}}')

ui_sources = add('ui-sources', f'{{isa = PBXSourcesBuildPhase; buildActionMask = 2147483647; files = {array([ui_build])}; runOnlyForDeploymentPostprocessing = 0;}}')
ui_frameworks = add('ui-frameworks', '{isa = PBXFrameworksBuildPhase; buildActionMask = 2147483647; files = (); runOnlyForDeploymentPostprocessing = 0;}')
ui_resources = add('ui-resources', '{isa = PBXResourcesBuildPhase; buildActionMask = 2147483647; files = (); runOnlyForDeploymentPostprocessing = 0;}')
ui_dependency = add('ui-dependency', f'{{isa = PBXTargetDependency; target = {app}; targetProxy = {proxy};}}')
project_common = {
    'CLANG_ENABLE_MODULES':'YES', 'CLANG_ENABLE_OBJC_ARC':'YES', 'IPHONEOS_DEPLOYMENT_TARGET':'18.0',
    'SDKROOT':'iphoneos', 'DEVELOPMENT_TEAM':quote(''), 'SWIFT_VERSION':'5.0', 'GCC_C_LANGUAGE_STANDARD':'gnu17',
    'CLANG_CXX_LANGUAGE_STANDARD':quote('gnu++20'), 'SWIFT_STRICT_CONCURRENCY':'complete',
}
app_common = {
    'ASSETCATALOG_COMPILER_APPICON_NAME':'AppIcon',
    'CODE_SIGN_ENTITLEMENTS':quote('Director/Director.entitlements'),
    'CODE_SIGN_STYLE':'Automatic', 'CURRENT_PROJECT_VERSION':'17', 'MARKETING_VERSION':'1.0',
    'GENERATE_INFOPLIST_FILE':'NO', 'INFOPLIST_FILE':quote('Director/Info.plist'),
    'PRODUCT_BUNDLE_IDENTIFIER':'com.said.director', 'PRODUCT_NAME':quote('$(TARGET_NAME)'),
    'TARGETED_DEVICE_FAMILY':quote('1,2'), 'SUPPORTED_PLATFORMS':quote('iphoneos iphonesimulator'),
    'SUPPORTS_MACCATALYST':'NO', 'SUPPORTS_MAC_DESIGNED_FOR_IPHONE_IPAD':'NO',
    'SUPPORTS_XR_DESIGNED_FOR_IPHONE_IPAD':'NO', 'ENABLE_PREVIEWS':'YES',
    'LD_RUNPATH_SEARCH_PATHS':array([quote('$(inherited)'),quote('@executable_path/Frameworks')]),
    'SWIFT_EMIT_LOC_STRINGS':'YES',
}
# Apple iOS 27 StoreKitTest headers themselves reference deprecated StoreKit 1 types.
# Suppress that Clang header diagnostic only for tests; Swift/app warnings stay enabled.
test_common = {
    'OTHER_SWIFT_FLAGS':quote('$(inherited) -Xcc -Wno-deprecated-declarations'),
    'CODE_SIGN_STYLE':'Automatic', 'GENERATE_INFOPLIST_FILE':'YES',
    'PRODUCT_BUNDLE_IDENTIFIER':'com.said.director.tests', 'PRODUCT_NAME':quote('$(TARGET_NAME)'),
    'TARGETED_DEVICE_FAMILY':quote('1,2'), 'SUPPORTED_PLATFORMS':quote('iphoneos iphonesimulator'),
    'TEST_HOST':quote('$(BUILT_PRODUCTS_DIR)/Director.app/$(BUNDLE_EXECUTABLE_FOLDER_PATH)/Director'),
    'BUNDLE_LOADER':quote('$(TEST_HOST)'),
    'LD_RUNPATH_SEARCH_PATHS':array([quote('$(inherited)'),quote('@executable_path/Frameworks'),quote('@loader_path/Frameworks')]),
}
widget_common = {
    'CODE_SIGN_STYLE':'Automatic', 'GENERATE_INFOPLIST_FILE':'NO', 'INFOPLIST_FILE':quote('DirectorWidgets/Info.plist'),
    'CURRENT_PROJECT_VERSION':app_common['CURRENT_PROJECT_VERSION'], 'MARKETING_VERSION':app_common['MARKETING_VERSION'],
    'PRODUCT_BUNDLE_IDENTIFIER':'com.said.director.widgets', 'PRODUCT_NAME':quote('$(TARGET_NAME)'),
    'SKIP_INSTALL':'YES', 'APPLICATION_EXTENSION_API_ONLY':'YES', 'SWIFT_EMIT_LOC_STRINGS':'YES',
    'TARGETED_DEVICE_FAMILY':quote('1,2'), 'SUPPORTED_PLATFORMS':quote('iphoneos iphonesimulator'),
    'SUPPORTS_MACCATALYST':'NO',
    'LD_RUNPATH_SEARCH_PATHS':array([quote('$(inherited)'),quote('@executable_path/Frameworks'),quote('@executable_path/../../Frameworks')]),
}
ui_common = {'CODE_SIGN_STYLE':'Automatic', 'GENERATE_INFOPLIST_FILE':'YES', 'PRODUCT_BUNDLE_IDENTIFIER':'com.said.director.uitests', 'PRODUCT_NAME':quote('$(TARGET_NAME)'), 'TARGETED_DEVICE_FAMILY':quote('1,2'), 'SUPPORTED_PLATFORMS':quote('iphoneos iphonesimulator'), 'TEST_TARGET_NAME':'Director', 'LD_RUNPATH_SEARCH_PATHS':array([quote('$(inherited)'),quote('@executable_path/Frameworks'),quote('@loader_path/Frameworks')])}
widget_test_common = {
    'CODE_SIGN_STYLE':'Automatic', 'GENERATE_INFOPLIST_FILE':'YES',
    'PRODUCT_BUNDLE_IDENTIFIER':'com.said.director.widgettests', 'PRODUCT_NAME':quote('$(TARGET_NAME)'),
    'TARGETED_DEVICE_FAMILY':quote('1,2'), 'SUPPORTED_PLATFORMS':quote('iphoneos iphonesimulator'),
    'LD_RUNPATH_SEARCH_PATHS':array([quote('$(inherited)'),quote('@executable_path/Frameworks'),quote('@loader_path/Frameworks')]),
}
lists = {}
for kind, common in [('project',project_common),('app',app_common),('test',test_common),('ui',ui_common),('widget',widget_common),('widget-test',widget_test_common)]:
    configurations=[]
    for mode in ['Debug','Release']:
        values = dict(common)
        if kind == 'project':
            values.update({'SWIFT_OPTIMIZATION_LEVEL':quote('-Onone' if mode == 'Debug' else '-O'), 'DEBUG_INFORMATION_FORMAT':quote('dwarf' if mode=='Debug' else 'dwarf-with-dsym')})
            if mode == 'Debug':
                values.update({'ENABLE_TESTABILITY':'YES', 'SWIFT_ACTIVE_COMPILATION_CONDITIONS':quote('DEBUG $(inherited)'), 'GCC_PREPROCESSOR_DEFINITIONS':array([quote('DEBUG=1'), quote('$(inherited)')])})
        configurations.append(add(f'{kind}-{mode}',f'{{isa = XCBuildConfiguration; buildSettings = {settings(values)}; name = {mode};}}'))
    lists[kind] = add(kind+'-config-list',f'{{isa = XCConfigurationList; buildConfigurations = {array(configurations)}; defaultConfigurationIsVisible = 0; defaultConfigurationName = Release;}}')
add('app-target',f'{{isa = PBXNativeTarget; buildConfigurationList = {lists["app"]}; buildPhases = {array([app_sources,app_frameworks,app_resources,widget_embed])}; buildRules = (); dependencies = {array([widget_dependency])}; name = Director; productName = Director; productReference = {app_product}; productType = "com.apple.product-type.application";}}')
add('test-target',f'{{isa = PBXNativeTarget; buildConfigurationList = {lists["test"]}; buildPhases = {array([test_sources,test_frameworks,test_resources])}; buildRules = (); dependencies = {array([dependency])}; name = DirectorTests; productName = DirectorTests; productReference = {test_product}; productType = "com.apple.product-type.bundle.unit-test";}}')
add('ui-target',f'{{isa = PBXNativeTarget; buildConfigurationList = {lists["ui"]}; buildPhases = {array([ui_sources,ui_frameworks,ui_resources])}; buildRules = (); dependencies = {array([ui_dependency])}; name = DirectorUITests; productName = DirectorUITests; productReference = {ui_product}; productType = "com.apple.product-type.bundle.ui-testing";}}')
add('widget-target',f'{{isa = PBXNativeTarget; buildConfigurationList = {lists["widget"]}; buildPhases = {array([widget_sources,widget_frameworks,widget_resources])}; buildRules = (); dependencies = (); name = DirectorWidgets; productName = DirectorWidgets; productReference = {widget_product}; productType = "com.apple.product-type.app-extension";}}')
add('widget-test-target',f'{{isa = PBXNativeTarget; buildConfigurationList = {lists["widget-test"]}; buildPhases = {array([widget_test_sources,widget_test_frameworks])}; buildRules = (); dependencies = (); name = DirectorWidgetTests; productName = DirectorWidgetTests; productReference = {widget_test_product}; productType = "com.apple.product-type.bundle.unit-test";}}')
add('project',f'{{isa = PBXProject; attributes = {{BuildIndependentTargetsInParallel = 1; LastUpgradeCheck = 2700; TargetAttributes = {{{app} = {{CreatedOnToolsVersion = 27.0; SystemCapabilities = {{com.apple.InAppPurchase = {{enabled = 1;}}; com.apple.WeatherKit = {{enabled = 1;}};}};}}; {tests} = {{CreatedOnToolsVersion = 27.0; TestTargetID = {app};}};}};}}; buildConfigurationList = {lists["project"]}; compatibilityVersion = "Xcode 14.0"; developmentRegion = en; hasScannedForEncodings = 0; knownRegions = (en, fr, Base,); mainGroup = {main_group}; productRefGroup = {products_group}; projectDirPath = ""; projectRoot = ""; targets = {array([app,tests,ui,widget,widget_tests])};}}')
folder = root/'Director.xcodeproj'
folder.mkdir(exist_ok=True)
(folder/'project.pbxproj').write_text('// !$*UTF8*$!\n{\n archiveVersion = 1;\n classes = {};\n objectVersion = 56;\n objects = {\n'+''.join(f'  {key} = {value};\n' for key,value in objects.items())+f' }};\n rootObject = {project};\n}}\n')
scheme = root/'Director.xcodeproj/xcshareddata/xcschemes/Director.xcscheme'
scheme.parent.mkdir(parents=True,exist_ok=True)
def reference(identifier, name, product):
    return f'<BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{identifier}" BuildableName="{product}" BlueprintName="{name}" ReferencedContainer="container:Director.xcodeproj"/>'
appref = reference(app,'Director','Director.app')
testref = reference(tests,'DirectorTests','DirectorTests.xctest')
uiref = reference(ui,'DirectorUITests','DirectorUITests.xctest')
widgettestref = reference(widget_tests,'DirectorWidgetTests','DirectorWidgetTests.xctest')
scheme.write_text(f'''<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion="2700" version="1.3">
 <BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES"><BuildActionEntries>
  <BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="YES" buildForArchiving="YES" buildForAnalyzing="YES">{appref}</BuildActionEntry>
  <BuildActionEntry buildForTesting="YES" buildForRunning="NO" buildForProfiling="NO" buildForArchiving="NO" buildForAnalyzing="NO">{testref}</BuildActionEntry>
 <BuildActionEntry buildForTesting="YES" buildForRunning="NO" buildForProfiling="NO" buildForArchiving="NO" buildForAnalyzing="NO">{uiref}</BuildActionEntry>
 <BuildActionEntry buildForTesting="YES" buildForRunning="NO" buildForProfiling="NO" buildForArchiving="NO" buildForAnalyzing="NO">{widgettestref}</BuildActionEntry>
 </BuildActionEntries></BuildAction>
 <TestAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.LLDB" shouldUseLaunchSchemeArgsEnv="YES"><StoreKitConfigurationFileReference identifier="../../Director.storekit"/><Testables><TestableReference skipped="NO">{testref}</TestableReference><TestableReference skipped="NO">{uiref}</TestableReference><TestableReference skipped="NO">{widgettestref}</TestableReference></Testables></TestAction>
 <LaunchAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.LLDB" launchStyle="0" useCustomWorkingDirectory="NO" ignoresPersistentStateOnLaunch="NO" debugDocumentVersioning="YES" debugServiceExtension="internal" allowLocationSimulation="YES"><BuildableProductRunnable runnableDebuggingMode="0">{appref}</BuildableProductRunnable></LaunchAction>
 <ProfileAction buildConfiguration="Release" shouldUseLaunchSchemeArgsEnv="YES" savedToolIdentifier="" useCustomWorkingDirectory="NO" debugDocumentVersioning="YES"><BuildableProductRunnable runnableDebuggingMode="0">{appref}</BuildableProductRunnable></ProfileAction>
 <AnalyzeAction buildConfiguration="Debug"/>
 <ArchiveAction buildConfiguration="Release" revealArchiveInOrganizer="YES"/>
</Scheme>
''')
local_scheme = scheme.with_name('Director Local Purchases.xcscheme')
local_scheme.write_text(scheme.read_text().replace('</LaunchAction>', '<StoreKitConfigurationFileReference identifier="../../Director.storekit"/></LaunchAction>'))
print(f'Created {folder} with {len(swift_files)} Swift source files and unit tests.')
