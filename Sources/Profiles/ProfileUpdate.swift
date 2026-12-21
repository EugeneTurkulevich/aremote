/// Brings copies of built-in profiles in the user's file up to date without losing the user's changes.
enum ProfileUpdate {
    /// `base` holds the built-in profiles as they were when the user got them: what differs from it is the user's own.
    /// A profile without a version is left alone, unless it is still the same as the built-in one.
    static func merge(user: [Profile], base: [Profile], builtIn: [Profile]) -> (user: [Profile], base: [Profile], updated: [String]) {
        var base = base, updated: [String] = []
        let merged = user.map { mine -> Profile in
            guard let new = builtIn.first(where: { $0.name == mine.name }), let newVersion = new.version else { return mine }
            func accept(_ p: Profile) -> Profile {
                base.removeAll { $0.name == new.name }
                base.append(new)
                updated.append(new.name)
                return p
            }
            guard let version = mine.version else { return mine.hasSameContent(as: new) ? accept(new) : mine }
            guard version < newVersion, let old = base.first(where: { $0.name == mine.name && $0.version == version }) else { return mine }

            var actions = new.actions
            for key in Set(mine.actions.keys).union(old.actions.keys) where mine.actions[key] != old.actions[key] {
                actions[key] = mine.actions[key]   // nil when the user has removed it
            }
            let removed = Set(old.apps).subtracting(mine.apps), added = mine.apps.filter { !old.apps.contains($0) && !new.apps.contains($0) }
            return accept(Profile(name: mine.name, version: newVersion, apps: new.apps.filter { !removed.contains($0) } + added,
                                  mode: mine.mode != old.mode ? mine.mode : new.mode,
                                  fullScreenMode: mine.fullScreenMode != old.fullScreenMode ? mine.fullScreenMode : new.fullScreenMode,
                                  actions: actions))
        }
        return (merged, base, updated)
    }
}
