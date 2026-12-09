# Copyright 2024 The Bonanza Authors. All rights reserved.
# Use of this source code is governed by a BSD-style license.

"""CcInfo provider implementation for Bonanza fork Phase 1."""

def _create_empty_debug_context():
    """Creates an empty debug context."""
    return struct(files = depset())

def _create_empty_compilation_context():
    """Creates an empty compilation context with default empty collections."""
    return struct(
        defines = depset(),
        direct_headers = [],
        direct_private_headers = [],
        direct_public_headers = [],
        direct_textual_headers = [],
        framework_includes = depset(),
        headers = depset(),
        includes = depset(),
        local_defines = depset(),
        quote_includes = depset(),
        system_includes = depset(),
        validation_artifacts = depset(),
    )

def _create_empty_linking_context():
    """Creates an empty linking context with default empty collections."""
    return struct(
        linker_inputs = depset(),
        user_link_flags = [],
        linkstamps = depset(),
        extra_link_time_library = None,
    )

def _debug_context_accessor(debug_context):
    """Creates a lazy accessor for debug_context."""
    ctx = debug_context if debug_context else _create_empty_debug_context()
    return lambda: ctx

def _transitive_libs_accessor(cc_native_library_info):
    """Creates a lazy accessor for transitive_native_libraries."""
    libs = (
        cc_native_library_info.libraries_to_link
        if cc_native_library_info
        else depset()
    )
    return lambda: libs

def _merge_compilation_contexts(contexts):
    """Merges multiple compilation contexts into a single context."""
    valid_contexts = [ctx for ctx in contexts if ctx]
    if not valid_contexts:
        return _create_empty_compilation_context()

    return struct(
        defines = depset(transitive = [ctx.defines for ctx in valid_contexts]),
        direct_headers = [
            h for ctx in valid_contexts for h in getattr(ctx, "direct_headers", [])
        ],
        direct_private_headers = [
            h for ctx in valid_contexts for h in getattr(ctx, "direct_private_headers", [])
        ],
        direct_public_headers = [
            h for ctx in valid_contexts for h in getattr(ctx, "direct_public_headers", [])
        ],
        direct_textual_headers = [
            h for ctx in valid_contexts for h in getattr(ctx, "direct_textual_headers", [])
        ],
        framework_includes = depset(
            transitive = [ctx.framework_includes for ctx in valid_contexts],
        ),
        headers = depset(transitive = [ctx.headers for ctx in valid_contexts]),
        includes = depset(transitive = [ctx.includes for ctx in valid_contexts]),
        local_defines = depset(transitive = [ctx.local_defines for ctx in valid_contexts]),
        quote_includes = depset(transitive = [ctx.quote_includes for ctx in valid_contexts]),
        system_includes = depset(transitive = [ctx.system_includes for ctx in valid_contexts]),
        validation_artifacts = depset(
            transitive = [getattr(ctx, "validation_artifacts", depset()) for ctx in valid_contexts],
        ),
    )

def _merge_linking_contexts(contexts):
    """Merges multiple linking contexts into a single context."""
    valid_contexts = [ctx for ctx in contexts if ctx]
    if not valid_contexts:
        return _create_empty_linking_context()

    extra_link_time_lib = None
    for ctx in valid_contexts:
        lib = getattr(ctx, "extra_link_time_library", None)
        if lib:
            extra_link_time_lib = lib
            break

    return struct(
        linker_inputs = depset(transitive = [ctx.linker_inputs for ctx in valid_contexts]),
        user_link_flags = [
            flag for ctx in valid_contexts for flag in getattr(ctx, "user_link_flags", [])
        ],
        linkstamps = depset(
            transitive = [getattr(ctx, "linkstamps", depset()) for ctx in valid_contexts],
        ),
        extra_link_time_library = extra_link_time_lib,
    )

def _cc_info_init(
        *,
        cc_native_library_info = None,
        compilation_context = None,
        debug_context = None,
        linking_context = None):
    """Initializes CcInfo provider fields."""
    return {
        "debug_context": _debug_context_accessor(debug_context),
        "compilation_context": compilation_context or _create_empty_compilation_context(),
        "linking_context": linking_context or _create_empty_linking_context(),
        "transitive_native_libraries": _transitive_libs_accessor(cc_native_library_info),
    }
