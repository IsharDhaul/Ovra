"""Plain, tested calculations used by the server (e.g. adaptive targets in Phase 3).

Rule: a number is computed in exactly one place. If OvraCore (Swift) already computes it,
the backend stores and serves it rather than computing it a second way.
"""
