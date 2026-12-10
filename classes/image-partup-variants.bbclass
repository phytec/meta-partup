# image-partup-variants.bbclass
#
# Build one partup package per target flash type from a single image recipe.
# Usable by any image recipe:
#
#   inherit image-partup-variants
#
# The flash types are names, not code (see image-types-partup.bbclass):
#   - PARTUP_FLASH_TYPE_DEFAULT is always built as the classic "partup" type
#   - every other name in PARTUP_FLASH_TYPES is built when it is listed in
#     MACHINE_FEATURES and the BSP configured a layout for it
#     (PARTUP_LAYOUT_CONFIG_<type>)
# and each package is named after its type: <image>-<machine>.<type>.partup.
# The list of types is BSP policy (PARTUP_FLASH_TYPES, PARTUP_LAYOUT_CONFIG_<type>
# in the machine configuration); this class only switches the mechanism on.
# Payloads such as .rootfs.ext4 or .rootfs.ubifs keep their names.

IMAGE_CLASSES += "image-types-partup"

PARTUP_FLASH_TYPES_AUTO = "1"
PARTUP_FLASH_TYPES_NAMING = "1"
