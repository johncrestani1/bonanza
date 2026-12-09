# Copyright 2024 The Bonanza Authors. All rights reserved.
# Use of this source code is governed by a BSD-style
# license that can be found in the LICENSE file.

"""CcInfo provider definition for C++ compilation and linking information.

This module defines the CcInfo provider which encapsulates all information
needed for C++ compilation and linking. It uses computed fields for lazy
evaluation of debug_context and transitive_native_libraries.
"""

load(
    ":cc_info_impl.bzl",
    "_cc_info_init",
    "_debug_context_accessor",
    "_transitive_libs_accessor",
)

# CcInfo provider definition with computed fields for lazy evaluation.
#
# Fields:
#   compilation_context: CcCompilationContext containing headers, includes,
#       defines, and other compilation-related information.
#   linking_context: CcLinkingContext containing libraries, linker inputs,
#       and other linking-related information.
#   debug_context: CcDebugContext (computed) containing debug information
#       files. Lazily computed from the linking context.
#   transitive_native_libraries: depset (computed) of all native libraries
#       in the transitive closure. Lazily computed from the linking context.
#
# Returns:
#   CcInfo: The provider symbol for use in rules.
#   _CcInfoRaw: The raw provider for internal use.
CcInfo, _CcInfoRaw = provider(
    doc = "Contains C++ compilation and linking information.",
    computed_fields = {
        "debug_context": _debug_context_accessor,
        "transitive_native_libraries": _transitive_libs_accessor,
    },
    init = _cc_info_init,
)
