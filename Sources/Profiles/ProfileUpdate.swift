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

            /// The new built-in actions, with what the user has changed in the old ones.
            func merge(_ mine: [String: Action]?, _ old: [String: Action]?, _ new: [String: Action]?) -> [String: Action] {
                let (mine, old) = (mine ?? [:], old ?? [:])
                var actions = new ?? [:]
                for key in Set(mine.keys).union(old.keys) where mine[key] != old[key] {
                    actions[key] = mine[key]   // nil when the user has removed it
                }
                return actions
            }
            let actions = merge(mine.actions, old.actions, new.actions)
            let trackpad = merge(mine.trackpadActions, old.trackpadActions, new.trackpadActions)
            let remote = merge(mine.remoteActions, old.remoteActions, new.remoteActions)
            let removed = Set(old.apps).subtracting(mine.apps), added = mine.apps.filter { !old.apps.contains($0) && !new.apps.contains($0) }
            return accept(Profile(name: mine.name, version: newVersion, apps: new.apps.filter { !removed.contains($0) } + added,
                                  mode: mine.mode != old.mode ? mine.mode : new.mode,
                                  fullScreenMode: mine.fullScreenMode != old.fullScreenMode ? mine.fullScreenMode : new.fullScreenMode,
                                  playerWindowMode: mine.playerWindowMode != old.playerWindowMode ? mine.playerWindowMode : new.playerWindowMode,
                                  freeSwipes: mine.freeSwipes != old.freeSwipes ? mine.freeSwipes : new.freeSwipes,
                                  pointer: mine.pointer != old.pointer ? mine.pointer : new.pointer,
                                  actions: actions, trackpadActions: trackpad.isEmpty ? nil : trackpad,
                                  remoteActions: remote.isEmpty ? nil : remote))
        }
        return (merged, base, updated)
    }
}
