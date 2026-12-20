# LOSP app stores for Vanilla builds, chosen in the LOSP setup wizard:
# LOSP_APP_STORE := none | fdroid | fdroid_aurora (GMS builds have the Play Store instead).

ifneq ($(filter fdroid fdroid_aurora,$(LOSP_APP_STORE)),)
PRODUCT_PACKAGES += FDroid
endif

ifeq ($(LOSP_APP_STORE),fdroid_aurora)
PRODUCT_PACKAGES += AuroraStore
endif

# GrapheneOS Apps (external/AppStore): installs and updates sandboxed Google Play.
PRODUCT_PACKAGES += AppStore
