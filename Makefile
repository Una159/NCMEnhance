ARCHS = arm64 arm64e
TARGET = iphone:clang:latest:15.0
THEOS_PACKAGE_SCHEME ?= rootless

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = NeteaseCloudMusicTweak
NeteaseCloudMusicTweak_FILES = \
    Sources/Core/NMSystemDock.swift \
    Tweak.xm \
    Sources/Core/NMDiagnostics.m \
    Sources/Core/NMDiagnosticSnapshot.m \
    Sources/Core/NMRuntimeScanner.m \
    Sources/Core/NMRuntimeIntrospection.m \
    Sources/Core/NMHostEnvironment.m \
    Sources/Core/NMCompatibility.m \
    Sources/Core/NMCompatibilityMatrix.m \
    Sources/Core/NMCompatibilityReport.m \
    Sources/Core/NMPreferences.m \
    Sources/Core/NMConfigurationCodec.m \
    Sources/Core/NMConfigurationPlan.m \
    Sources/Core/NMFeatureRegistry.m \
    Sources/Core/NMFeatureStatus.m \
    Sources/Core/NMVisualPreview.m \
    Sources/Core/NMVisualReview.m \
    Sources/Core/NMSettingsSearch.m \
    Sources/Core/NMSettingsHome.m \
    Sources/Core/NMPanelThemePolicy.m \
    Sources/Core/NMEventStore.m \
    Sources/Core/NMEventFilter.m \
    Sources/Core/NMExperienceSurfacePolicy.m \
    Sources/Core/NMExperienceSuppressionStats.m \
    Sources/Core/NMExperienceSuppressionEngine.m \
    Sources/Core/NMExperienceClassCatalog.m \
    Sources/Core/NMInterfaceComponentContract.m \
    Sources/Core/NMInterfaceVerificationStore.m \
    Sources/Core/NMSelfCheck.m \
    Sources/Core/NMHostLifecycleMonitor.m \
    Sources/Core/NMSettingsContractAnalyzer.m \
    Sources/Core/NMSettingsContractValidator.m \
    Sources/Core/NMSettingsModelResolver.m \
    Sources/Core/NMSettingsSectionContract.m \
    Sources/Core/NMSettingsReadiness.m \
    Sources/Core/NMSettingsRuntimeInventory.m \
    Sources/Core/NMSettingsRuntimeDrift.m \
    Sources/Core/NMRuntimeFingerprint.m \
    Sources/Core/NMSettingsContractRegistry.m \
    Sources/Core/NMRuntimeCompatibilityBaseline.m \
    Sources/Core/NMNativeSettingsTransaction.m \
    Sources/Core/NMNativeMutationPlan.m \
    Sources/Core/NMNativeInvocationGuard.m \
    Sources/Core/NMNativeOwnershipContract.m \
    Sources/Core/NMNativeInvocationAdapter.m \
    Sources/Core/NMSettingsModelConstructionContract.m \
    Sources/Core/NMSettingsSectionObjectShape.m \
    Sources/Core/NMSettingsActionContract.m \
    Sources/Core/NMSettingsContractCandidate.m \
    Sources/Core/NMDeviceContractVerification.m \
    Sources/Core/NMNativeSettingsVerificationReport.m \
    Sources/Features/NMLaunchAd.m \
    Sources/Features/NMInternalAdFilter.m \
    Sources/Features/NMPopupSuppression.m \
    Sources/Features/NMExperienceFastPath.m \
    Sources/Features/NMInterfaceHierarchyObserver.m \
    Sources/Features/NMInterfaceVisualAdapter.m Sources/Features/NMStrongGlassAdapter.m Sources/Features/NMHostSurfaceDiagnostics.m \
    Sources/Features/NMSettingsEntry.m \
    Sources/Features/NMSettingsInlineEntry.m \
    Sources/Features/NMUniversalSettingsGesture.m \
    Sources/Features/NMSettingsHostAdapter.m \
    Sources/Features/NMNativeSettingsProbe.m \
    Sources/Features/NMNativeSettingsBridge.m \
    Sources/Features/NMNativeSettingsMutationExecutor.m \
    Sources/Features/NMNativeSettingsBridgeEvidence.m \
    Sources/Features/NMNativeSettingsEvidenceCollector.m \
    Sources/Settings/NMSettingsDataSource.m \
    Sources/Settings/NMPanelTheme.m \
    Sources/Settings/NMDiagnosticsViewController.m \
    Sources/Settings/NMExperienceStatisticsViewController.m \
    Sources/Settings/NMInterfaceVerificationViewController.m \
    Sources/Settings/NMHomeBarStyleViewController.m \
    Sources/Settings/NMVisualPreviewViewController.m \
    Sources/Settings/NMVisualTargetViewController.m \
    Sources/Settings/NMVisualReviewViewController.m \
    Sources/Settings/NMProjectStatusViewController.m \
    Sources/Settings/NMEnhanceSettingsController.m

NeteaseCloudMusicTweak_CFLAGS = -fobjc-arc -Wall
NeteaseCloudMusicTweak_FRAMEWORKS = Foundation UIKit CoreGraphics QuartzCore UniformTypeIdentifiers Metal PhotosUI ImageIO

NM_FLEX_DIR := $(THEOS_PROJECT_DIR)/.theos/ncm-flex
NeteaseCloudMusicTweak_CFLAGS += -DNM_LINK_FLEX=1
NeteaseCloudMusicTweak_FRAMEWORKS += WebKit Security SceneKit SwiftUI Combine
NeteaseCloudMusicTweak_SWIFTFLAGS += -swift-version 5 -import-objc-header "$(THEOS_PROJECT_DIR)/Sources/Core/NMPanelBridge.h"
NeteaseCloudMusicTweak_LIBRARIES += sqlite3 z c++
NeteaseCloudMusicTweak_LDFLAGS += -Wl,-force_load,$(NM_FLEX_DIR)/libFLEX.a

include $(THEOS_MAKE_PATH)/tweak.mk

before-all::
	@bash "$(THEOS_PROJECT_DIR)/Scripts/build-flex-cn.sh" "$(NM_FLEX_DIR)"
