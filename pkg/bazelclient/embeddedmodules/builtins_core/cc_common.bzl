# Copyright 2024 The Bonanza Authors. All rights reserved.
# Use of this source code is governed by a BSD-style license.

"""cc_common module shim for Bonanza fork Phase 2.

This module provides minimal cc_common functions required by rules_rust 0.56.0.
"""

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
    """Creates a FeatureConfiguration from a cc_toolchain.

    Args:
        ctx: The rule context. Used to access package-level features.
        cc_toolchain: The CcToolchainInfo provider. Required.
        language: The language to configure for. Currently unused.
        requested_features: List of feature names to enable.
        unsupported_features: List of feature names to disable.

    Returns:
        A FeatureConfiguration provider.
    """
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
    """Returns the tool path for a given action.

    Args:
        feature_configuration: A FeatureConfiguration provider.
        action_name: The action name (e.g., "c++-link-executable").

    Returns:
        The tool path as a string.
    """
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
    """Returns environment variables for a given action.

    Args:
        feature_configuration: A FeatureConfiguration provider.
        action_name: The action name.
        variables: A CcLinkVariables struct for template expansion.

    Returns:
        Dict of environment variable names to values.
    """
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
    """Creates link variables used for linking actions.

    Args:
        cc_toolchain: CcToolchainInfo provider.
        feature_configuration: FeatureConfiguration provider.
        output_file: Optional output File.
        param_file: Optional parameter File.
        library_search_directories: Optional depset of -L directories.
        runtime_library_search_directories: Optional depset of -rpath directories.
        user_link_flags: List of additional link flags.
        is_using_linker: True when using linker, False for archiver.
        is_linking_dynamic_library: True when creating a dynamic library.
        must_keep_debug: When False, exposes strip_debug_symbols variable.
        use_test_only_flags: When True, sets is_cc_test variable.
        is_static_linking_mode: Unused, for API compatibility.

    Returns:
        CcLinkVariables struct.
    """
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
# get_memory_inefficient_command_line (Phase 3 stub)
# =============================================================================

def get_memory_inefficient_command_line(*, feature_configuration, action_name, variables = None):
    """Returns flattened command line flags for a given action.

    TODO: Phase 3 implementation with full template expansion.
    """
    return []

# =============================================================================
# Public API
# =============================================================================

cc_common = struct(
    configure_features = configure_features,
    is_enabled = is_enabled,
    action_is_enabled = action_is_enabled,
    get_tool_for_action = get_tool_for_action,
    get_environment_variables = get_environment_variables,
    create_link_variables = create_link_variables,
    get_memory_inefficient_command_line = get_memory_inefficient_command_line,
    FeatureConfiguration = FeatureConfiguration,
    CcLinkVariables = CcLinkVariables,
    ACTION_NAMES = ACTION_NAMES,
)
