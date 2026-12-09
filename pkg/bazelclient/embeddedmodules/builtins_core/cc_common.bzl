# Copyright 2024 The Bonanza Authors. All rights reserved.
# Use of this source code is governed by a BSD-style license.

"""cc_common module shim for Bonanza fork Phase 2+3.

This module provides minimal cc_common functions required by rules_rust 0.56.0.

Phase 2 functions:
- configure_features, get_tool_for_action, get_environment_variables, create_link_variables

Phase 3 functions:
- create_linker_input, create_library_to_link, create_linking_context
- merge_cc_infos, get_memory_inefficient_command_line
"""

load(
    ":cc_providers.bzl",
    "CcCompilationContext",
    "CcLinkingContext",
    "LibraryToLink",
    "LinkerInput",
)
load(":cc_info.bzl", "CcInfo")

# =============================================================================
# Action Name Constants
# =============================================================================

ACTION_NAMES = struct(
    c_compile = "c-compile",
    cpp_compile = "c++-compile",
    cpp_header_parsing = "c++-header-parsing",
    cpp_link_executable = "c++-link-executable",
    cpp_link_dynamic_library = "c++-link-dynamic-library",
    cpp_link_nodeps_dynamic_library = "c++-link-nodeps-dynamic-library",
    cpp_link_static_library = "c++-link-static-library",
    assemble = "assemble",
    preprocess_assemble = "preprocess-assemble",
    strip = "strip",
)

CPP_LINK_EXECUTABLE_ACTION_NAME = ACTION_NAMES.cpp_link_executable
CPP_LINK_DYNAMIC_LIBRARY_ACTION_NAME = ACTION_NAMES.cpp_link_dynamic_library
CPP_LINK_NODEPS_DYNAMIC_LIBRARY_ACTION_NAME = ACTION_NAMES.cpp_link_nodeps_dynamic_library
CPP_LINK_STATIC_LIBRARY_ACTION_NAME = ACTION_NAMES.cpp_link_static_library

# =============================================================================
# FeatureConfiguration Provider
# =============================================================================

FeatureConfiguration = provider(
    doc = "Contains the configuration of enabled/disabled features for a C++ toolchain.",
    fields = {
        "enabled_features": "List of feature names that are enabled",
        "disabled_features": "List of feature names that are disabled",
        "action_configs": "Dict mapping action names to tool paths",
        "cc_toolchain": "Reference to the underlying cc_toolchain",
    },
)

# =============================================================================
# CcLinkVariables Provider
# =============================================================================

CcLinkVariables = provider(
    doc = "Variables for link actions, used for template expansion.",
    fields = {
        "cc_toolchain": "The cc_toolchain used to create these variables.",
        "feature_configuration": "The feature configuration for this link action.",
        "output_execpath": "The execpath of the linker output file.",
        "linker_param_file": "Path to the linker parameter file.",
        "library_search_directories": "Depset of directories for -L.",
        "runtime_library_search_directories": "Depset of directories for -rpath.",
        "user_link_flags": "List of user-provided link flags.",
        "is_using_linker": "True if using linker, False if using archiver.",
        "is_linking_dynamic_library": "True if creating a dynamic library.",
        "must_keep_debug": "If False, exposes strip_debug_symbols variable.",
        "use_test_only_flags": "If True, sets is_cc_test variable.",
        "is_static_linking_mode": "Unused parameter for compatibility.",
    },
)

# =============================================================================
# Internal Constants
# =============================================================================

_DEFAULT_FEATURES = [
    "no_legacy_features",
    "dependency_file",
    "random_seed",
    "supports_pic",
    "supports_dynamic_linker",
]

_ACTION_TO_TOOL_ATTR = {
    ACTION_NAMES.cpp_link_executable: "ld_executable",
    ACTION_NAMES.cpp_link_dynamic_library: "ld_executable",
    ACTION_NAMES.cpp_link_nodeps_dynamic_library: "ld_executable",
    ACTION_NAMES.cpp_link_static_library: "ar_executable",
    ACTION_NAMES.c_compile: "compiler_executable",
    ACTION_NAMES.cpp_compile: "compiler_executable",
    ACTION_NAMES.assemble: "compiler_executable",
    ACTION_NAMES.preprocess_assemble: "compiler_executable",
    ACTION_NAMES.strip: "strip_executable",
}

# =============================================================================
# configure_features helpers
# =============================================================================

def _resolve_tool_path(cc_toolchain, action_name):
    """Resolves the tool path for a given action from the cc_toolchain."""
    tool_attr = _ACTION_TO_TOOL_ATTR.get(action_name)
    if not tool_attr:
        return None

    tool_path = getattr(cc_toolchain, tool_attr, None)
    if tool_path:
        return tool_path

    if hasattr(cc_toolchain, "tool_paths"):
        tool_paths = cc_toolchain.tool_paths
        attr_to_key = {
            "ld_executable": "ld",
            "ar_executable": "ar",
            "compiler_executable": "gcc",
            "strip_executable": "strip",
        }
        key = attr_to_key.get(tool_attr, tool_attr.replace("_executable", ""))
        return tool_paths.get(key)

    return None

def _build_action_configs(cc_toolchain):
    """Builds a mapping of action names to tool paths from the cc_toolchain."""
    action_configs = {}
    for action_name in _ACTION_TO_TOOL_ATTR.keys():
        tool_path = _resolve_tool_path(cc_toolchain, action_name)
        if tool_path:
            action_configs[action_name] = tool_path
    return action_configs

def _compute_enabled_features(cc_toolchain, requested_features, unsupported_features):
    """Computes the final set of enabled features."""
    enabled = list(_DEFAULT_FEATURES)

    if hasattr(cc_toolchain, "features") and cc_toolchain.features:
        for feature in cc_toolchain.features:
            if feature not in enabled:
                enabled.append(feature)

    for feature in requested_features:
        if feature not in enabled:
            enabled.append(feature)

    unsupported_set = {f: True for f in unsupported_features}
    enabled = [f for f in enabled if f not in unsupported_set]
    disabled = [f for f in unsupported_features if f in requested_features or f in _DEFAULT_FEATURES]

    return enabled, disabled

# =============================================================================
# configure_features
# =============================================================================

def configure_features(ctx = None, cc_toolchain = None, *, language = None, requested_features = [], unsupported_features = []):
    """Creates a FeatureConfiguration from a cc_toolchain."""
    if cc_toolchain == None:
        fail("cc_toolchain is required for configure_features")

    all_requested = list(requested_features)
    if ctx != None and hasattr(ctx, "features"):
        for feature in ctx.features:
            if feature not in all_requested:
                all_requested.append(feature)

    all_unsupported = list(unsupported_features)
    if ctx != None and hasattr(ctx, "disabled_features"):
        for feature in ctx.disabled_features:
            if feature not in all_unsupported:
                all_unsupported.append(feature)

    enabled_features, disabled_features = _compute_enabled_features(
        cc_toolchain,
        all_requested,
        all_unsupported,
    )

    action_configs = _build_action_configs(cc_toolchain)

    return FeatureConfiguration(
        enabled_features = enabled_features,
        disabled_features = disabled_features,
        action_configs = action_configs,
        cc_toolchain = cc_toolchain,
    )

# =============================================================================
# is_enabled / action_is_enabled
# =============================================================================

def is_enabled(*, feature_configuration, feature_name):
    """Returns True if the given feature is enabled."""
    return feature_name in feature_configuration.enabled_features

def action_is_enabled(*, feature_configuration, action_name):
    """Returns True if the given action is enabled."""
    return action_name in feature_configuration.action_configs

# =============================================================================
# get_tool_for_action
# =============================================================================

def get_tool_for_action(*, feature_configuration, action_name):
    """Returns the tool path for a given action."""
    if action_name in feature_configuration.action_configs:
        return feature_configuration.action_configs[action_name]

    cc_toolchain = feature_configuration.cc_toolchain
    tool_path = _resolve_tool_path(cc_toolchain, action_name)
    if tool_path:
        return tool_path

    fail("No tool found for action: " + action_name)

# =============================================================================
# get_environment_variables
# =============================================================================

def get_environment_variables(*, feature_configuration, action_name, variables = None):
    """Returns environment variables for a given action."""
    env = {}
    cc_toolchain = feature_configuration.cc_toolchain

    toolchain_env = getattr(cc_toolchain, "env", {})
    if toolchain_env:
        env.update(toolchain_env)

    return env

# =============================================================================
# create_link_variables
# =============================================================================

def create_link_variables(
        cc_toolchain,
        feature_configuration,
        *,
        output_file = None,
        param_file = None,
        library_search_directories = None,
        runtime_library_search_directories = None,
        user_link_flags = [],
        is_using_linker = True,
        is_linking_dynamic_library = False,
        must_keep_debug = True,
        use_test_only_flags = False,
        is_static_linking_mode = True):
    """Creates link variables used for linking actions."""
    if library_search_directories == None:
        library_search_directories = depset()
    elif type(library_search_directories) == "list":
        library_search_directories = depset(library_search_directories)

    if runtime_library_search_directories == None:
        runtime_library_search_directories = depset()
    elif type(runtime_library_search_directories) == "list":
        runtime_library_search_directories = depset(runtime_library_search_directories)

    if user_link_flags == None:
        user_link_flags = []
    elif type(user_link_flags) == "depset":
        user_link_flags = user_link_flags.to_list()

    output_execpath = None
    if output_file != None:
        if hasattr(output_file, "path"):
            output_execpath = output_file.path
        else:
            output_execpath = output_file

    linker_param_file = None
    if param_file != None:
        if hasattr(param_file, "path"):
            linker_param_file = param_file.path
        else:
            linker_param_file = param_file

    return CcLinkVariables(
        cc_toolchain = cc_toolchain,
        feature_configuration = feature_configuration,
        output_execpath = output_execpath,
        linker_param_file = linker_param_file,
        library_search_directories = library_search_directories,
        runtime_library_search_directories = runtime_library_search_directories,
        user_link_flags = user_link_flags,
        is_using_linker = is_using_linker,
        is_linking_dynamic_library = is_linking_dynamic_library,
        must_keep_debug = must_keep_debug,
        use_test_only_flags = use_test_only_flags,
        is_static_linking_mode = is_static_linking_mode,
    )

# =============================================================================
# Phase 3: create_library_to_link
# =============================================================================

def create_library_to_link(
        *,
        actions,
        feature_configuration = None,
        cc_toolchain = None,
        static_library = None,
        pic_static_library = None,
        dynamic_library = None,
        interface_library = None,
        alwayslink = False,
        objects = None,
        pic_objects = None):
    """Creates a LibraryToLink provider instance.

    Args:
        actions: The ctx.actions object (required by API, unused in shim).
        feature_configuration: Optional FeatureConfiguration.
        cc_toolchain: Optional CcToolchainInfo.
        static_library: Static library file (.a, .lib).
        pic_static_library: Position-independent static library.
        dynamic_library: Dynamic library file (.so, .dylib, .dll).
        interface_library: Import library for Windows DLLs.
        alwayslink: If True, use --whole-archive.
        objects: Object files for linking.
        pic_objects: Position-independent object files.

    Returns:
        LibraryToLink provider instance.
    """
    if actions == None:
        fail("create_library_to_link: 'actions' parameter is required")

    has_library = (
        static_library != None or
        pic_static_library != None or
        dynamic_library != None or
        interface_library != None or
        objects != None or
        pic_objects != None
    )
    if not has_library:
        fail("create_library_to_link: at least one library artifact must be specified")

    objects_depset = None
    if objects != None:
        if type(objects) == "depset":
            objects_depset = objects
        else:
            objects_depset = depset(objects)

    pic_objects_depset = None
    if pic_objects != None:
        if type(pic_objects) == "depset":
            pic_objects_depset = pic_objects
        else:
            pic_objects_depset = depset(pic_objects)

    return LibraryToLink(
        static_library = static_library,
        pic_static_library = pic_static_library,
        dynamic_library = dynamic_library,
        interface_library = interface_library,
        alwayslink = alwayslink,
        objects = objects_depset,
        pic_objects = pic_objects_depset,
    )

# =============================================================================
# Phase 3: create_linker_input
# =============================================================================

def create_linker_input(
        *,
        owner,
        libraries = None,
        user_link_flags = None,
        additional_inputs = None):
    """Creates a LinkerInput provider instance.

    Args:
        owner: Label of the target that produced these inputs (required).
        libraries: Depset of LibraryToLink.
        user_link_flags: List of user linker flags.
        additional_inputs: Depset of additional files.

    Returns:
        LinkerInput provider instance.
    """
    if owner == None:
        fail("create_linker_input: 'owner' parameter is required")

    if libraries == None:
        libraries_depset = depset()
    elif type(libraries) == "depset":
        libraries_depset = libraries
    else:
        libraries_depset = depset(libraries)

    if user_link_flags == None:
        flags_list = []
    elif type(user_link_flags) == "depset":
        flags_list = user_link_flags.to_list()
    else:
        flags_list = list(user_link_flags)

    if additional_inputs == None:
        additional_depset = depset()
    elif type(additional_inputs) == "depset":
        additional_depset = additional_inputs
    else:
        additional_depset = depset(additional_inputs)

    return LinkerInput(
        owner = owner,
        libraries = libraries_depset,
        user_link_flags = flags_list,
        additional_inputs = additional_depset,
    )

# =============================================================================
# Phase 3: create_linking_context
# =============================================================================

def create_linking_context(
        *,
        linker_inputs = None,
        owner = None,
        libraries_to_link = None,
        user_link_flags = None,
        additional_inputs = None):
    """Creates a CcLinkingContext from linker inputs.

    Args:
        linker_inputs: Depset of LinkerInput.
        owner: Label (unused, for API compat).
        libraries_to_link: Deprecated.
        user_link_flags: Deprecated.
        additional_inputs: Deprecated.

    Returns:
        CcLinkingContext provider.
    """
    if linker_inputs == None:
        linker_inputs = depset()
    elif type(linker_inputs) == "list":
        linker_inputs = depset(linker_inputs)

    return CcLinkingContext(
        linker_inputs = linker_inputs,
    )

# =============================================================================
# Phase 3: merge_cc_infos
# =============================================================================

def merge_cc_infos(*, direct_cc_infos = [], cc_infos = []):
    """Merges multiple CcInfo providers into one.

    Args:
        direct_cc_infos: CcInfo providers with directly exported headers.
        cc_infos: CcInfo providers for transitive-only headers.

    Returns:
        Merged CcInfo provider.
    """
    all_headers = []
    all_includes = []
    all_quote_includes = []
    all_system_includes = []
    all_framework_includes = []
    all_defines = []
    all_local_defines = []
    all_linker_inputs = []

    all_cc_infos = list(direct_cc_infos) + list(cc_infos)

    for cc_info in all_cc_infos:
        if cc_info == None:
            continue

        compilation_ctx = getattr(cc_info, "compilation_context", None)
        if compilation_ctx != None:
            headers = getattr(compilation_ctx, "headers", None)
            if headers != None:
                all_headers.append(headers)
            includes = getattr(compilation_ctx, "includes", None)
            if includes != None:
                all_includes.append(includes)
            quote_includes = getattr(compilation_ctx, "quote_includes", None)
            if quote_includes != None:
                all_quote_includes.append(quote_includes)
            system_includes = getattr(compilation_ctx, "system_includes", None)
            if system_includes != None:
                all_system_includes.append(system_includes)
            framework_includes = getattr(compilation_ctx, "framework_includes", None)
            if framework_includes != None:
                all_framework_includes.append(framework_includes)
            defines = getattr(compilation_ctx, "defines", None)
            if defines != None:
                all_defines.append(defines)
            local_defines = getattr(compilation_ctx, "local_defines", None)
            if local_defines != None:
                all_local_defines.append(local_defines)

        linking_ctx = getattr(cc_info, "linking_context", None)
        if linking_ctx != None:
            linker_inputs = getattr(linking_ctx, "linker_inputs", None)
            if linker_inputs != None:
                all_linker_inputs.append(linker_inputs)

    merged_compilation_context = CcCompilationContext(
        headers = depset(transitive = all_headers) if all_headers else depset(),
        includes = depset(transitive = all_includes) if all_includes else depset(),
        quote_includes = depset(transitive = all_quote_includes) if all_quote_includes else depset(),
        system_includes = depset(transitive = all_system_includes) if all_system_includes else depset(),
        framework_includes = depset(transitive = all_framework_includes) if all_framework_includes else depset(),
        defines = depset(transitive = all_defines) if all_defines else depset(),
        local_defines = depset(transitive = all_local_defines) if all_local_defines else depset(),
    )

    merged_linking_context = CcLinkingContext(
        linker_inputs = depset(transitive = all_linker_inputs) if all_linker_inputs else depset(),
    )

    return CcInfo(
        compilation_context = merged_compilation_context,
        linking_context = merged_linking_context,
    )

# =============================================================================
# Phase 3: get_memory_inefficient_command_line (full implementation)
# =============================================================================

def _is_windows_msvc(enabled_features, cc_toolchain):
    """Determines if we're using MSVC-style flags."""
    msvc_features = ["msvc_env", "windows_export_all_symbols", "compiler_cl"]
    for feature in msvc_features:
        if feature in enabled_features:
            return True
    if cc_toolchain:
        target_cpu = getattr(cc_toolchain, "cpu", "")
        if "msvc" in target_cpu or "windows" in target_cpu:
            return True
    return False

def _to_list(value):
    """Converts a value to a list, handling depsets and None."""
    if value == None:
        return []
    if type(value) == "depset":
        return value.to_list()
    if type(value) == "list":
        return value
    return [value]

def _get_path(file_or_path):
    """Extracts path from a File object or returns the string path."""
    if file_or_path == None:
        return None
    if hasattr(file_or_path, "path"):
        return file_or_path.path
    return str(file_or_path)

def get_memory_inefficient_command_line(*, feature_configuration, action_name, variables = None):
    """Returns flattened command line flags for a given action.

    Args:
        feature_configuration: FeatureConfiguration to query.
        action_name: Name of the action.
        variables: CcLinkVariables for template expansion.

    Returns:
        List of command line flag strings.
    """
    flags = []

    if variables == None:
        return flags

    cc_toolchain = getattr(feature_configuration, "cc_toolchain", None)
    enabled_features = getattr(feature_configuration, "enabled_features", [])
    is_msvc = _is_windows_msvc(enabled_features, cc_toolchain)

    # Output file path
    output_execpath = getattr(variables, "output_execpath", None)
    if output_execpath:
        if is_msvc:
            flags.append("/OUT:" + output_execpath)
        else:
            flags.extend(["-o", output_execpath])

    # Library search directories (-L)
    library_search_directories = getattr(variables, "library_search_directories", None)
    if library_search_directories:
        for dir in _to_list(library_search_directories):
            if is_msvc:
                flags.append("/LIBPATH:" + dir)
            else:
                flags.append("-L" + dir)

    # Runtime library search directories (-rpath)
    runtime_library_search_directories = getattr(variables, "runtime_library_search_directories", None)
    if runtime_library_search_directories:
        for dir in _to_list(runtime_library_search_directories):
            if not is_msvc:
                flags.append("-Wl,-rpath," + dir)

    # User link flags
    user_link_flags = getattr(variables, "user_link_flags", None)
    if user_link_flags:
        flags.extend(_to_list(user_link_flags))

    # Shared library flag
    is_linking_dynamic_library = getattr(variables, "is_linking_dynamic_library", False)
    if is_linking_dynamic_library:
        if is_msvc:
            flags.append("/DLL")
        else:
            flags.append("-shared")

    # Linker param file (response file)
    linker_param_file = getattr(variables, "linker_param_file", None)
    if linker_param_file:
        flags.append("@" + linker_param_file)

    return flags

# =============================================================================
# Public API
# =============================================================================

cc_common = struct(
    # Phase 2 functions
    configure_features = configure_features,
    is_enabled = is_enabled,
    action_is_enabled = action_is_enabled,
    get_tool_for_action = get_tool_for_action,
    get_environment_variables = get_environment_variables,
    create_link_variables = create_link_variables,
    # Phase 3 functions
    create_library_to_link = create_library_to_link,
    create_linker_input = create_linker_input,
    create_linking_context = create_linking_context,
    merge_cc_infos = merge_cc_infos,
    get_memory_inefficient_command_line = get_memory_inefficient_command_line,
    # Providers and constants
    FeatureConfiguration = FeatureConfiguration,
    CcLinkVariables = CcLinkVariables,
    ACTION_NAMES = ACTION_NAMES,
)
