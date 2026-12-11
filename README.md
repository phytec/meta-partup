# meta-partup

OpenEmbedded/Yocto layer providing the `partup` tool recipes and the
`image-types-partup` image class to build `.partup` packages.

## Usage

Add the layer to `bblayers.conf`, then in your machine or image configuration:

```
IMAGE_CLASSES += "image-types-partup"
IMAGE_FSTYPES += "partup"
```

The class builds on the image type machinery of `image.bbclass`, so it applies
to recipes inheriting `image`. Classes that honour `IMAGE_CLASSES` without
inheriting `image.bbclass` (e.g. `baremetal-image`) are skipped and produce no
partup package.

## Class variables

| Variable                 | Description                                                                                          |
|--------------------------|------------------------------------------------------------------------------------------------------|
| `PARTUP_PACKAGE_FILES`   | Files (from `DEPLOY_DIR_IMAGE` or `IMGDEPLOYDIR`) included in the package                            |
| `PARTUP_PACKAGE_DEPENDS` | Recipes whose `do_deploy` (or `recipe:task`) must run before packaging                               |
| `PARTUP_IMAGE_TYPEDEP`   | Image types of the recipe whose artifacts are packaged, e.g. `ext4`; must be set, see below          |
| `PARTUP_PACKAGE_SUFFIX`  | Package file suffix (default `.partup`)                                                              |
| `PARTUP_LAYOUT_CONFIG`   | Layout YAML file name (default `${IMAGE_LINK_NAME}.yaml`)                                            |
| `PARTUP_SEARCH_PATH`     | Search path for the layout file (default: recipe dir and `files/partup` in each `BBPATH` entry)      |
| `PARTUP_SECTIONS`        | Names of optional `# BEGIN_<NAME>` / `# END_<NAME>` blocks; enabled by `PARTUP_SECTION_<name> = "1"` |
| `PARTUP_ARRAYS`          | Names of `# ARRAY_<NAME>` templates, expanded from `PARTUP_ARRAY_<name>`, replacing `@KEY@`          |

## Flash types

A `.partup` package targets one flash type. Flash types are plain names, no
type is known to the class code. `PARTUP_FLASH_TYPE_DEFAULT` (default `mmc`)
is the type of the classic `partup` image type and is always available. Further
types are listed in `PARTUP_FLASH_TYPES` and use the image type
`partup-<type>`. Requesting that image type directly also enables the type, so
`IMAGE_FSTYPES += "partup-nand"` works without `PARTUP_FLASH_TYPES`.

| Variable                       | Description                                                                        |
|--------------------------------|------------------------------------------------------------------------------------|
| `PARTUP_FLASH_TYPE_DEFAULT`    | Type of the `partup` image type (default `mmc`)                                    |
| `PARTUP_FLASH_TYPES`           | Additional flash type names                                                        |
| `PARTUP_FLASH_TYPES_AUTO`      | `1`: add `partup-<type>` to `IMAGE_FSTYPES` for types in `MACHINE_FEATURES`        |
| `PARTUP_FLASH_TYPES_NAMING`    | `1`: name packages `<image>.<type>.partup` instead of `<image>.rootfs.partup`      |
| `PARTUP_LAYOUT_CONFIG_<type>`  | Layout file of an additional type (empty: type is not built)                       |
| `PARTUP_PACKAGE_FILES_<type>`  | Files of the package                                                               |
| `PARTUP_PACKAGE_DEPENDS_<type>`| Recipes to deploy first (default: `PARTUP_PACKAGE_DEPENDS`)                        |
| `PARTUP_IMAGE_TYPEDEP_<type>`  | Image types of the package payloads (must be set, no fallback to the unsuffixed name) |
| `PARTUP_NAME_SUFFIX_<type>`    | Package name suffix (default `.<type>`)                                            |

Every type is staged in its own directory `${PARTUP_BUILD_DIR}-<type>` and has
its own tasks (`do_copy_source_files_<type>`, `do_layout_config_<type>`,
`do_image_partup_<type>`), so types never overwrite each other's `layout.yaml`.
Variable overrides apply as usual, e.g. `PARTUP_LAYOUT_CONFIG_nand:update = ""`
disables a type for RAUC builds.

### Payload image types

A package contains artifacts that this image recipe produces itself, such as
`${IMAGE_LINK_NAME}.ext4`. `PARTUP_IMAGE_TYPEDEP` (and
`PARTUP_IMAGE_TYPEDEP_<type>`) list the image types of those artifacts and must
be set for every built type; leaving them unset is a parse error. The value is
passed to OE-Core's `IMAGE_TYPEDEP:<image type>`, which makes `image.bbclass`
build these types, even when they are not in `IMAGE_FSTYPES`, and run their
`do_image_<type>` tasks before the package is created. Files deployed by other
recipes are not listed here; they are ordered with `PARTUP_PACKAGE_DEPENDS`.

A package that contains no artifact of its own recipe, only files deployed by
other recipes, sets the variable to `""` explicitly.

The class adds its image types to `IMAGE_TYPES`, which is a documentation-only
list of requestable types that nothing reads back.

Recipes opt in with `inherit image-partup-variants`, which enables the
automatic selection and the type-based naming. Only partup packages are
renamed; payloads like `.rootfs.ext4` keep their names.

Every package also gets the unversioned `${IMAGE_LINK_NAME}` symlink and an
output manifest entry that OE-Core creates for image types. OE-Core names those
after the image type, which for an additional flash type (`partup-nand`) does
not match the package file (`.partup`), so the class declares the package
suffix as an extra subimage of the task.

The layout file is expanded with the BitBake datastore, so `${VAR}` references
may be used in it.

## License

This layer is licensed under the MIT License. See [LICENSE](LICENSE) for
details.

## Maintainer

Copyright © 2026 PHYTEC Messtechnik GmbH

Maintainer: Martin Schwan <m.schwan@phytec.de>
