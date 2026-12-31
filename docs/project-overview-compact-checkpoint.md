# Compact project overview — existing route refinement

Base: frozen Foundation `c972b2a6e8ae43190aa63e046cb40caead402c4e`. The prior overview already had name→overview, direct chat links, description/progress/instructions/context/files/chats, scoped demo file manager, dark/system and auth-gate behavior. No second route, new data model, permission change, live connection or duplicate feature.

## Measured UX gap and improvement

Actual widget-test layout through the workspace sidebar (logical pixels, original app test font, initial scroll position):

| Viewport | Original first chat top | Compact first chat bounds | Original file shortcut top | Compact file shortcut bounds |
|---|---:|---:|---:|---:|
| 320×640 | 1340 (700 below fold) | 422–486 | 1120 | 570–618 |
| 390×844 | 1168 (324 below fold) | 370–426 | 960 | 502–550 |

Both destinations now fully fit the initial viewport at normal test scale. Description and true sample step progress share one summary panel; project chat rows are early, directly actionable. Files tile offers a separate accessible direct-navigation shortcut and inline expand control. Files, stages, instructions and context/memory use compact horizontal glass tiles with exact counts; each expands/collapses locally and preserves all previous detail/source labels. Empty sections explicitly show no records. No synthetic data masquerades as real project memory or files.

Expansion is route-local and resets on leaving/reopening another project, lock or sign-out. Sidebar direct chat and last-active chat behavior are unchanged. The overview filters visible chat membership to its exact project as an additional UI defense, not a Core ACL. File manager keeps original project scope. Existing shared porcelain/sakura and dark/system GlassPanel components, 24 radius/8 gap, haptics, and RU/EN labels remain.

## Verification

Six focused new widget tests: 320/390 first-fold acceptance, expand/collapse, scoped/direct chat, project-switch reset, foreign membership rejection, Russian dark/system enlarged text (1.5×), and honest empty sections. Existing workspace tests updated for intentional collapsed defaults and lock reset; file browser tests unchanged. Cloud Flutter 3.47.5 pinned dependencies, analyzer/full offline gate. Actual offscreen widget capture 390×844 light EN and 820×900 dark RU at 1.5× with SDK Roboto/MaterialIcons capture fonts, inspected visually; not native iOS screenshots. No Android/iOS compile, physical device, real Core, private data, GPU or Windows accessed. Review-only independent branch, owner decides merge.
