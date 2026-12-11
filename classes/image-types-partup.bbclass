# image-types-partup.bbclass
#
# Image class to create .partup packages. Enable with:
#   IMAGE_CLASSES += "image-types-partup"
#   IMAGE_FSTYPES += "partup"
#
# See README.md for the supported PARTUP_* variables.

PARTUP_PACKAGE_SUFFIX ?= ".partup"
PARTUP_PACKAGE_FILES ??= ""
PARTUP_PACKAGE_DEPENDS ??= ""

# Image types of this recipe whose deployed artifacts are packaged, e.g. "ext4".
# They are passed to IMAGE_TYPEDEP:<image type>, which makes image.bbclass build
# them (even if they are not in IMAGE_FSTYPES) and run their do_image_<type>
# tasks before the package is created. Like PARTUP_PACKAGE_FILES and
# PARTUP_LAYOUT_CONFIG, every flash type needs its own variable
# (PARTUP_IMAGE_TYPEDEP_<type>); there is no fallback to the unsuffixed one and
# no default: leaving it unset is an error. Set it to "" for a package that
# contains no artifacts of this recipe, only files deployed by other recipes.
# The variable is deliberately not declared here, so that unset and "" can be
# told apart.

PARTUP_LAYOUT_CONFIG ??= "${IMAGE_LINK_NAME}.yaml"
PARTUP_SEARCH_PATH ?= "${THISDIR}:${@':'.join('%s/files/partup' % p for p in '${BBPATH}'.split(':'))}"
PARTUP_LAYOUT_CONFIG_FULL_PATH = "${@bb.utils.which(d.getVar('PARTUP_SEARCH_PATH'), d.getVar('PARTUP_LAYOUT_CONFIG'))}"

# Flash types
# -----------
# Every partup package targets one flash type. Types are plain names listed in
# PARTUP_FLASH_TYPES; none of them is known to the code of this class.
#
#   PARTUP_FLASH_TYPE_DEFAULT  The type that is always available. It is the
#                              classic "partup" image type and uses the
#                              unsuffixed PARTUP_* variables.
#   PARTUP_FLASH_TYPES         Additional types. A type is built when its name
#                              is in MACHINE_FEATURES (or when its image type
#                              "partup-<type>" is requested in IMAGE_FSTYPES)
#                              and a layout is configured for it.
#   PARTUP_FLASH_TYPES_AUTO    "1": add the image types of the enabled types to
#                              IMAGE_FSTYPES automatically.
#   PARTUP_FLASH_TYPES_NAMING  "1": name each package after its type instead of
#                              ".rootfs", i.e. <image>-<machine>.<type>.partup.
#
# For an additional type <type>, settings are read from the variable name with
# "_<type>" appended: PARTUP_LAYOUT_CONFIG_<type>, PARTUP_PACKAGE_FILES_<type>,
# PARTUP_PACKAGE_DEPENDS_<type> (defaults to PARTUP_PACKAGE_DEPENDS) and
# PARTUP_NAME_SUFFIX_<type> (defaults to ".<type>"). Overrides work as usual,
# e.g. PARTUP_LAYOUT_CONFIG_<type>:update = "" disables a type for RAUC.
#
# Each type is staged in its own directory ${PARTUP_BUILD_DIR}-<type>.
PARTUP_FLASH_TYPE_DEFAULT ??= "mmc"
PARTUP_FLASH_TYPES ??= ""
PARTUP_FLASH_TYPES_AUTO ??= "0"
PARTUP_FLASH_TYPES_NAMING ??= "0"

# IMAGE_TYPES is the documentation-only list of image types a build can request.
# oe-core never reads it back, and neither does this class; we only add our own
# types to it for discoverability, as dm-verity-img and uefi_capsule do. The
# image types of the additional flash types are added when they are enabled.
IMAGE_TYPES += "partup"

PARTUP_BUILD_DIR = "${WORKDIR}/build-partup"

PARTUP_SECTIONS ??= ""
PARTUP_ARRAYS ??= ""

def partup_sha256sum(filename, d):
    import hashlib

    filepath = os.path.join(d.getVar('PARTUP_BUILD_DIR'), filename)
    h = hashlib.sha256()
    buf = bytearray(128 * 1024)
    view = memoryview(buf)

    with open(filepath, 'rb', buffering=0) as f:
        while True:
            size = f.readinto(buf)
            if size == 0:
                break
            h.update(view[:size])

    return h.hexdigest()

def partup_type_dir(d, t, expand=True):
    # The unexpanded form keeps TMPDIR/WORKDIR out of task hashes when it is
    # used in IMAGE_CMD, where image.bbclass expands the command with TMPDIR
    # removed so that it is resolved when the task runs.
    return '%s-%s' % (d.getVar('PARTUP_BUILD_DIR', expand), t)

def partup_default_type(d):
    return d.getVar('PARTUP_FLASH_TYPE_DEFAULT') or 'mmc'

def partup_is_default(d, t):
    return t == partup_default_type(d)

# Image type, variable suffix and task suffix of a flash type
def partup_fstype(d, t):
    return 'partup' if partup_is_default(d, t) else 'partup-' + t

def partup_tag(d, t):
    return '' if partup_is_default(d, t) else '_' + t

def partup_typevar(d, name, t):
    value = d.getVar(name + partup_tag(d, t))
    if value is None and name == 'PARTUP_PACKAGE_DEPENDS':
        value = d.getVar(name)
    return value or ''

def partup_copy_source_files(d, t):
    import shutil

    deploy_dir_image = d.getVar('DEPLOY_DIR_IMAGE')
    imgdeploydir = d.getVar('IMGDEPLOYDIR')
    build_dir = partup_type_dir(d, t)

    # We always regenerate files in the build directory, so remove previous ones
    if os.path.exists(build_dir):
        shutil.rmtree(build_dir)

    os.mkdir(build_dir)

    # Copy source files from deploy directory to build directory
    for f in partup_typevar(d, 'PARTUP_PACKAGE_FILES', t).split():
        deploy_dir_image_f = os.path.join(deploy_dir_image, f)
        imgdeploydir_f = os.path.join(imgdeploydir, f)
        build_dir_f = os.path.join(build_dir, f)
        if os.path.exists(deploy_dir_image_f):
            shutil.copy(deploy_dir_image_f, build_dir_f)
        elif os.path.exists(imgdeploydir_f):
            shutil.copy(imgdeploydir_f, build_dir_f)
        else:
            bb.fatal('File \'{}\' neither found in DEPLOY_DIR_IMAGE nor IMGDEPLOYDIR'.format(f))

def partup_layout_config(d, t):
    import re

    name = partup_typevar(d, 'PARTUP_LAYOUT_CONFIG', t)
    config_in = bb.utils.which(d.getVar('PARTUP_SEARCH_PATH'), name) if name else ''
    if not config_in:
        bb.fatal("Layout '%s' of flash type '%s' not found in PARTUP_SEARCH_PATH" % (name, t))

    # Expand the layout for this type, so helpers like partup_sha256sum() look
    # into the type's staging directory.
    build_dir = partup_type_dir(d, t)
    d = d.createCopy()
    d.setVar('PARTUP_BUILD_DIR', build_dir)
    d.setVar('PARTUP_PACKAGE_FILES', partup_typevar(d, 'PARTUP_PACKAGE_FILES', t))
    config_out = os.path.join(build_dir, 'layout.yaml')

    sections = d.getVar('PARTUP_SECTIONS').split()
    arrays = d.getVar('PARTUP_ARRAYS').split()
    reflags = re.DOTALL | re.MULTILINE

    with open(config_in, 'r') as f:
        content = d.expand(f.read())
        for s in sections:
            d.setVarFlag('PARTUP_SECTION_' + s, 'type', 'boolean')
            if oe.data.typed_value('PARTUP_SECTION_' + s, d):
                exp = r'#\s?(BEGIN|END)_{0}(\n|$)'.format(s.upper())
                content = re.sub(exp, r'', content, flags=reflags)
            else:
                exp = r'#\s?BEGIN_{0}(.*?)(?:#\s?END_{0}(\n|$))'.format(s.upper())
                content = re.sub(exp, r'', content, flags=reflags)
        for a in arrays:
            exp = r'#\s?ARRAY_{0}(.*?)(?:#\s?ARRAY_{0})'.format(a.upper())
            inst = re.findall(exp, content, flags=reflags)
            for i in inst:
                repl = ''
                for e in d.getVar('PARTUP_ARRAY_' + a).split():
                    repl += i.replace(r'@KEY@', e)
                content = re.sub(exp, repl, content, flags=reflags)

    with open(config_out, 'w') as f:
        f.write(re.sub(r'[\t ]+\n', r'\n', content, flags=reflags))

def partup_define_python_task(d, name, body):
    d.setVar(name, body)
    d.setVarFlag(name, 'python', '1')
    d.setVarFlag(name, 'func', '1')
    d.setVarFlag(name, 'filename', 'image-types-partup.bbclass')
    d.setVarFlag(name, 'lineno', '1')

# Register image types, tasks and directories for all requested flash types.
# The handler runs on RecipePreFinalise, the last point before image.bbclass
# generates the do_image_<type> tasks in its anonymous python function, so the
# image types appended to IMAGE_FSTYPES and the IMAGE_TYPEDEP values set here
# are picked up. An anonymous python function of this class would run too late:
# those run in inheritance order and image.bbclass is inherited first.
def partup_setup_flash_types(d):
    # IMAGE_CLASSES is honoured by classes other than image.bbclass, e.g.
    # baremetal-image. Those have no IMAGE_FSTYPES task generation to build on,
    # so they are not partup recipes.
    if not bb.data.inherits_class('image', d):
        return

    default = partup_default_type(d)
    machine_features = (d.getVar('MACHINE_FEATURES') or '').split()
    fstypes = (d.getVar('IMAGE_FSTYPES') or '').split()
    auto = d.getVar('PARTUP_FLASH_TYPES_AUTO') == '1'
    naming = d.getVar('PARTUP_FLASH_TYPES_NAMING') == '1'

    types = [default]
    for t in d.getVar('PARTUP_FLASH_TYPES').split():
        if t not in types:
            types.append(t)
    # Requesting the image type of a flash type enables it on its own
    for fs in fstypes:
        if fs.startswith('partup-'):
            t = fs[len('partup-'):]
            if t not in types:
                types.append(t)

    active = []
    for t in types:
        fs = partup_fstype(d, t)
        if fs in fstypes:
            active.append(t)
        elif not partup_is_default(d, t) and auto and t in machine_features \
                and partup_typevar(d, 'PARTUP_LAYOUT_CONFIG', t):
            d.appendVar('IMAGE_FSTYPES', ' ' + fs)
            active.append(t)
        elif not partup_is_default(d, t):
            bb.note("partup: flash type '%s' is not built: image type '%s' is "
                    "not in IMAGE_FSTYPES and the type is not enabled by "
                    "MACHINE_FEATURES and PARTUP_LAYOUT_CONFIG_%s" % (t, fs, t))

    for t in active:
        fs = partup_fstype(d, t)
        tag = partup_tag(d, t)
        if not partup_is_default(d, t):
            d.appendVar('IMAGE_TYPES', ' ' + fs)
        files = partup_typevar(d, 'PARTUP_PACKAGE_FILES', t)
        if not files:
            bb.fatal("partup: flash type '%s' is built but PARTUP_PACKAGE_FILES%s "
                     "is empty, the package would contain layout.yaml only" % (t, tag))
        copy_task = 'do_copy_source_files' + tag
        layout_task = 'do_layout_config' + tag
        image_task = 'do_image_' + fs.replace('-', '_')

        # Packaging; ${IMAGE_NAME} is resolved when the task runs
        typedeps_var = 'PARTUP_IMAGE_TYPEDEP' + tag
        typedeps = d.getVar(typedeps_var)
        if typedeps is None:
            bb.fatal("partup: %s is not set for flash type '%s'; list the image "
                     "types of this recipe whose artifacts are in "
                     "PARTUP_PACKAGE_FILES%s, or set it to \"\" if the package "
                     "contains no artifacts of this recipe" % (typedeps_var, t, tag))
        for dep in typedeps.split():
            if not d.getVar('IMAGE_CMD:' + dep.split('.')[0]):
                bb.fatal("partup: %s lists '%s', which has no IMAGE_CMD" % (typedeps_var, dep))
        if not typedeps.split():
            bb.note("partup: flash type '%s' has no image type dependencies, "
                    "PARTUP_PACKAGE_FILES%s must list only files deployed by "
                    "other recipes (PARTUP_PACKAGE_DEPENDS%s)" % (t, tag, tag))

        d.setVar('IMAGE_CMD:' + fs, "partup_package '%s' '${PARTUP_PACKAGE_SUFFIX}' ${PARTUP_PACKAGE_FILES%s}" % (partup_type_dir(d, t, False), tag))
        d.setVar('IMAGE_TYPEDEP:' + fs, typedeps)
        d.appendVarFlag(image_task, 'depends', ' partup-native:do_populate_sysroot')
        d.appendVarFlag(image_task, 'recrdeptask', ' do_deploy')
        d.appendVarFlag(image_task, 'deptask', ' do_image_complete')

        # OE-Core names the unversioned symlink and the output manifest entry
        # ${IMAGE_LINK_NAME}.<subimage>, taking <subimage> from the task's
        # subimages flag, which it fills with the image type. The package is
        # named after PARTUP_PACKAGE_SUFFIX instead, so for an additional flash
        # type (image type partup-nand, file .partup) nothing matches and
        # create_symlinks() skips it. Declare the subimage of the file we
        # actually write; the image type stays a subimage that no file matches,
        # which create_symlinks() and the output manifest both ignore.
        #
        # Only with type-based naming, because the link name is
        # ${IMAGE_BASENAME}${IMAGE_MACHINE_SUFFIX}${IMAGE_NAME_SUFFIX}: without
        # the per-task IMAGE_NAME_SUFFIX below, every flash type would claim the
        # same ${IMAGE_LINK_NAME}.partup and overwrite each other's symlink.
        subimage = (d.getVar('PARTUP_PACKAGE_SUFFIX') or '').lstrip('.')
        if naming and subimage and subimage != fs:
            d.appendVarFlag(image_task, 'subimages', ' ' + subimage)

        # Staging and layout
        partup_define_python_task(d, copy_task, "    partup_copy_source_files(d, '%s')\n" % t)
        partup_define_python_task(d, layout_task, "    partup_layout_config(d, '%s')\n" % t)
        d.appendVarFlag(copy_task, 'vardeps',
                        ' PARTUP_PACKAGE_FILES%s PARTUP_IMAGE_TYPEDEP%s' % (tag, tag))
        deps = []
        for dep in partup_typevar(d, 'PARTUP_PACKAGE_DEPENDS', t).split():
            deps.append(dep if ':' in dep else dep + ':do_deploy')
        d.appendVarFlag(copy_task, 'depends', ' '.join(deps))

        layout = partup_typevar(d, 'PARTUP_LAYOUT_CONFIG', t)
        layout_path = bb.utils.which(d.getVar('PARTUP_SEARCH_PATH'), layout) if layout else ''
        if layout_path:
            d.setVarFlag(layout_task, 'file-checksums', '%s:%s' % (layout_path, os.path.exists(layout_path)))
        d.appendVarFlag(layout_task, 'vardeps', ' PARTUP_LAYOUT_CONFIG%s PARTUP_SECTIONS PARTUP_ARRAYS' % tag)
        for sec in (d.getVar('PARTUP_SECTIONS') or '').split():
            d.appendVarFlag(layout_task, 'vardeps', ' PARTUP_SECTION_' + sec)
        for arr in (d.getVar('PARTUP_ARRAYS') or '').split():
            d.appendVarFlag(layout_task, 'vardeps', ' PARTUP_ARRAY_' + arr)

        after = ' '.join('do_image_' + f.split('.')[0].replace('-', '_') for f in typedeps.split())
        bb.build.addtask(copy_task, layout_task, after, d)
        bb.build.addtask(layout_task, image_task, 'do_image', d)
        bb.build.addtask(image_task, 'do_image_complete', None, d)

        # Only this package is named after its flash type; the payloads
        # (.rootfs.ext4, .rootfs.ubifs, ...) keep their names.
        if naming:
            suffix = d.getVar('PARTUP_NAME_SUFFIX' + tag) or '.' + t
            override = 'IMAGE_NAME_SUFFIX:task-image-' + fs
            d.setVar(override, suffix)
            d.appendVarFlag(image_task, 'vardeps', ' ' + override)

DEPENDS += "partup-native"

# Shell helper shared by all flash types.
#   $1: directory containing the staged files and layout.yaml
#   $2: package suffix, appended to IMAGE_NAME
#   $3...: files to include (layout.yaml is added automatically)
# IMAGE_NAME is only resolved when the task runs, so task-local overrides of
# IMAGE_NAME_SUFFIX also apply to the package, not just to OE-Core's symlink
# and output manifest.
partup_package() {
    local build_dir="$1"
    local suffix="$2"
    shift 2

    partup \
        package \
        "${IMGDEPLOYDIR}/${IMAGE_NAME}${suffix}" \
        -C "${build_dir}" \
        "$@" layout.yaml
}

addhandler partup_flash_types_handler
partup_flash_types_handler[eventmask] = "bb.event.RecipePreFinalise"
python partup_flash_types_handler() {
    partup_setup_flash_types(d)
}
