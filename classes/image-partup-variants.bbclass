# image-partup-variants.bbclass
#
# Build one partup package per target flash type from a single image recipe.
# Usable by any image recipe:
#
#   inherit image-partup-variants
#
# This is a shortcut for IMAGE_CLASSES += "image-types-partup"; the class now
# behaves the same either way. The flash types are names, not code (see
# image-types-partup.bbclass): the first name in PARTUP_FLASH_TYPES is built as
# the "partup" image type, every other name is built when it is listed in
# MACHINE_FEATURES and the BSP configured a layout for it
# (PARTUP_LAYOUT_CONFIG_<type>). Each package is named after its type,
# <image>-<machine>.<type>.partup, and payloads such as .rootfs.ext4 or
# .rootfs.ubifs keep their names.
#
# The list of types is BSP policy: PARTUP_FLASH_TYPES and
# PARTUP_LAYOUT_CONFIG_<type> in the machine configuration.

IMAGE_CLASSES += "image-types-partup"
