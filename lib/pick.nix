# `pick set "name"`: [ set.name ] if the pinned nixpkgs has it, else []. Lets a
# renamed or dropped package skip quietly instead of failing the whole build.
lib: set: name: lib.optional (builtins.hasAttr name set) (builtins.getAttr name set)
