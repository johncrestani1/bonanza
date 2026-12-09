# Copyright 2024 The Bonanza Authors. All rights reserved.
# Use of this source code is governed by a BSD-style license.
#
# C++ Provider Definitions for Bonanza Fork - Phase 1
#
# This module defines the core providers used by C++ rules to communicate
# compilation and linking information between targets.

"""C++ providers for the Bonanza build system.

This module contains provider definitions for C++ compilation and linking:
- CcCompilationContext: Compilation information (headers, includes, defines)
- CcLinkingContext: Linking information (libraries, link flags)
- LinkerInput: Single linker input unit
- LibraryToLink: Library artifact representation
- CcDebugContext: Debug information (debug files, dwp)
- CcToolchainConfigInfo: Toolchain configuration
"""

# =============================================================================
# CcCompilationContext
# =============================================================================

CcCompilationContext = provider(
    doc = "Contains compilation information for C++ targets.",
    fields = {
        "headers": "depset of File - Headers needed for compilation",
        "includes": "depset of string - Include directories to add to the compile line",
        "quote_includes": "depset of string - Quote include directories (for #include \"...\")",
        "system_includes": "depset of string - System include directories (for #include <...>)",
        "framework_includes": "depset of string - Framework include directories (macOS)",
        "defines": "depset of string - Preprocessor defines to propagate to dependents",
        "local_defines": "list of string - Preprocessor defines not propagated to dependents",
        "direct_headers": "list of File - Headers directly provided by this target",
        "direct_public_headers": "list of File - Public headers directly provided by this target",
        "direct_private_headers": "list of File - Private headers directly provided by this target",
        "direct_textual_headers": "list of File - Textual headers directly provided by this target",
        "validation_artifacts": "depset of File - Artifacts for validation actions",
    },
)

# =============================================================================
# CcLinkingContext
# =============================================================================

CcLinkingContext = provider(
    doc = "Contains linking information for C++ targets.",
    fields = {
        "linker_inputs": "depset of LinkerInput - Inputs to the linker",
    },
)

# =============================================================================
# LinkerInput
# =============================================================================

LinkerInput = provider(
    doc = "Represents a single linker input unit.",
    fields = {
        "owner": "Label - The target that produced this linker input",
        "libraries": "depset of LibraryToLink - Libraries to link",
        "user_link_flags": "list of string - User-provided linker flags",
        "additional_inputs": "depset of File - Additional inputs needed by the linker",
    },
)

# =============================================================================
# LibraryToLink
# =============================================================================

LibraryToLink = provider(
    doc = "Represents a library artifact for linking.",
    fields = {
        "static_library": "File or None - Static library file (.a, .lib)",
        "pic_static_library": "File or None - Position-independent static library",
        "dynamic_library": "File or None - Dynamic library file (.so, .dylib, .dll)",
        "interface_library": "File or None - Import library for dynamic linking (.dll.a, .lib)",
        "alwayslink": "bool - Whether to always link this library (--whole-archive)",
        "objects": "depset of File - Object files for static linking",
        "pic_objects": "depset of File - Position-independent object files",
        "lto_bitcode_files": "depset of File - LTO bitcode files for link-time optimization",
        "pic_lto_bitcode_files": "depset of File - Position-independent LTO bitcode files",
        "resolved_symlink_dynamic_library": "File or None - Resolved symlink for dynamic library",
        "resolved_symlink_interface_library": "File or None - Resolved symlink for interface library",
    },
)

# =============================================================================
# CcDebugContext
# =============================================================================

CcDebugContext = provider(
    doc = "Contains debug information for C++ targets.",
    fields = {
        "debug_files": "depset of File - Debug files (.dwo, .pdb) for this target",
        "dwp_files": "depset of File - DWARF package files for Fission debug info",
        "transitive_debug_files": "depset of File - Debug files from this target and dependencies",
    },
)

# =============================================================================
# CcToolchainConfigInfo
# =============================================================================

CcToolchainConfigInfo = provider(
    doc = "Contains C++ toolchain configuration information.",
    fields = {
        "action_configs": "list of action_config - Configurations for toolchain actions",
        "features": "list of feature - Feature definitions for the toolchain",
        "artifact_name_patterns": "list of artifact_name_pattern - Patterns for artifact naming",
        "cxx_builtin_include_directories": "list of string - Built-in include directories",
    },
)

# =============================================================================
# Helper Functions
# =============================================================================

def create_compilation_context(
        headers = None,
        includes = None,
        quote_includes = None,
        system_includes = None,
        framework_includes = None,
        defines = None,
        local_defines = None,
        direct_headers = None,
        direct_public_headers = None,
        direct_private_headers = None,
        direct_textual_headers = None,
        validation_artifacts = None):
    """Creates a CcCompilationContext with default values.

    Args:
        headers: depset of File - Headers needed for compilation.
        includes: depset of string - Include directories.
        quote_includes: depset of string - Quote include directories.
        system_includes: depset of string - System include directories.
        framework_includes: depset of string - Framework include directories.
        defines: depset of string - Preprocessor defines to propagate.
        local_defines: list of string - Local preprocessor defines.
        direct_headers: list of File - Direct headers.
        direct_public_headers: list of File - Direct public headers.
        direct_private_headers: list of File - Direct private headers.
        direct_textual_headers: list of File - Direct textual headers.
        validation_artifacts: depset of File - Validation artifacts.

    Returns:
        A CcCompilationContext provider instance.
    """
    return CcCompilationContext(
        headers = headers if headers != None else depset(),
        includes = includes if includes != None else depset(),
        quote_includes = quote_includes if quote_includes != None else depset(),
        system_includes = system_includes if system_includes != None else depset(),
        framework_includes = framework_includes if framework_includes != None else depset(),
        defines = defines if defines != None else depset(),
        local_defines = local_defines if local_defines != None else [],
        direct_headers = direct_headers if direct_headers != None else [],
        direct_public_headers = direct_public_headers if direct_public_headers != None else [],
        direct_private_headers = direct_private_headers if direct_private_headers != None else [],
        direct_textual_headers = direct_textual_headers if direct_textual_headers != None else [],
        validation_artifacts = validation_artifacts if validation_artifacts != None else depset(),
    )

def create_linking_context(linker_inputs = None):
    """Creates a CcLinkingContext with default values.

    Args:
        linker_inputs: depset of LinkerInput - Inputs to the linker.

    Returns:
        A CcLinkingContext provider instance.
    """
    return CcLinkingContext(
        linker_inputs = linker_inputs if linker_inputs != None else depset(),
    )

def create_linker_input(owner, libraries = None, user_link_flags = None, additional_inputs = None):
    """Creates a LinkerInput with default values.

    Args:
        owner: Label - The target that produced this linker input.
        libraries: depset of LibraryToLink - Libraries to link.
        user_link_flags: list of string - User-provided linker flags.
        additional_inputs: depset of File - Additional inputs.

    Returns:
        A LinkerInput provider instance.
    """
    return LinkerInput(
        owner = owner,
        libraries = libraries if libraries != None else depset(),
        user_link_flags = user_link_flags if user_link_flags != None else [],
        additional_inputs = additional_inputs if additional_inputs != None else depset(),
    )
