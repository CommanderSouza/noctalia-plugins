# Ricardo's Noctalia plugins

This Git source follows the community-plugins layout: each plugin lives in a
top-level directory named after the second half of its manifest ID. These are
local forks; their original IDs are retained to preserve existing settings.

| Directory | Plugin ID |
| --- | --- |
| `keybind-cheatsheet/` | `kenn/keybind-cheatsheet` |
| `umbriel-settings/` | `ricardo/umbriel-settings` |
| `vm-manager/` | `ricardo/vm-manager` |

`catalog.toml` is generated from the manifests and is required by Noctalia
when this repository is used as a Git source. After a manifest/version change,
run `python3 .github/workflows/scripts/update-catalog.py` and include the
updated catalog in the same commit as the plugin. Keep the source folders
outside this repository until the Git source is published and verified.

Once the repository is published, add it with:

```sh
noctalia msg plugins source add my-plugins-git git https://git.disroot.org/souzaricardo/noctalia-plugins
```

Do not remove the existing `my-plugins` path source until the Git source has
installed and enabled the desired plugin IDs.
