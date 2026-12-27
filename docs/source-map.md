# Source map

Start with the [documentation index](README.md) for the public contract.
Use this map to find the implementation and a focused check. The three
entry points are [pizarra](../src/pizarra.pas) for the hub,
[tiza](../src/tiza.pas) for the CLI and host daemon, and
[pzweb](../src/pzweb.pas) for the HTTP adapter. Search by routine name
to find the implementation even as line numbers change.

## From a send to a delivery

1. **Identify the caller.** [Configuration](../src/pzconfig.pas) selects the
   identity. In [tiza](../src/tiza.pas), `SendRequest` exchanges a request
   constructed by `BuildSend` in the [wire unit](../src/pzproto.pas).
   Check [identity selection](cli.md#tiza-global-behavior) and
   [authentication](wire-protocol.md#authentication-and-identity) first.
2. **Resolve the destination.** In [the hub](../src/pizarra.pas),
   `TPizarra.HandleConnect` handles the connection. Follow `DoSend` and
   `SendMulti` for routing and destination expansion. The
   [multi-recipient check](../scripts/test-send-multi.sh) exercises mixed
   destinations. Each resolved recipient has a separate journal entry.
3. **Check durability.** In [the store](../src/pzstore.pas),
   `TPzStore.Append` assigns the sequence, calls `AppendJournal` and saves
   state. A failed journal sync can leave the outcome uncertain. Inspect
   the [response semantics](wire-protocol.md#common-responses) before retrying.
4. **Follow the route.** `TPizarra.TryDeliver` builds the envelope using
   `BuildDelivery` in [pzconfig](../src/pzconfig.pas). Local delivery uses
   `DeliverTmux` in [pztmux](../src/pztmux.pas). For remote delivery inspect
   `TTizaDaemon.DeliverOne` in [tiza](../src/tiza.pas) and the
   [push](wire-protocol.md#remote-delivery) or [dial](wire-protocol.md#reverse-dial)
   protocol. The [delivery modes](architecture.md#delivery-modes) also
   cover inbox-only teams.
5. **Distinguish delivery from reading.** `TPzStore.MarkDelivered` advances
   a team's delivery mark. `TPizarra.RetryPending` handles pending work.
   `TPzStore.Unread` uses a separate inbox cursor. Use `tiza inbox --keep`
   to inspect unread messages without advancing it. A delivery mark alone
   cannot establish that a person read a message or completed a task.

## Hub state and controls

The [state layout](operations.md#persistent-state) identifies the durable
record for each feature. The [architecture](architecture.md) explains the
relationship between those records and their projections.

| Area | Implementation | Contract or focused check |
| --- | --- | --- |
| Startup and private paths | [pzlayout](../src/pzlayout.pas), [pzconfig](../src/pzconfig.pas), [example configurations](../examples/) | [Configuration](configuration.md), [bootstrap](../scripts/test-bootstrap-layout.sh), [private files](../scripts/test-private-config.sh), [trusted paths](../scripts/test-trusted-path-resolution.sh), [state directory](../scripts/test-state-dir.sh) |
| Connections and framing | [pznet](../src/pznet.pas) owns TCP workers. [pzproto](../src/pzproto.pas) defines request and reply shapes. | [Framing](wire-protocol.md#framing), [security model](security.md) |
| Organization and history | [pzdb](../src/pzdb.pas) handles SQLite. In the hub follow `HandleTeam`, `HandleGroup`, `HandleProject` and `HandleApp`. | [Administrative commands](wire-protocol.md#administrative-command-families), [app and project check](../scripts/test-app-project.sh) |
| Tasks and workflows | [pztasks](../src/pztasks.pas) manages task cards. [pzworkflow](../src/pzworkflow.pas) manages dependencies and transitions. Inspect `HandleTask` and `HandleWorkflow` together for a linked task. | [Workflow rules](workflows.md), [integration matrix](testing.md#tasks-and-workflows) |
| Headers and activity | [pzconfig](../src/pzconfig.pas) renders headers. [pzmanual](../src/pzmanual.pas) supplies the embedded guide. The hub handles activity and holds. | [Headers](cli.md#delivery-header-configuration), [holds](cli.md#activity-and-delivery-holds), [group blocking](../scripts/test-group-onblock.sh) |
| Journal and live events | [pzstore](../src/pzstore.pas) owns journal and cursors. [pzlog](../src/pzlog.pas) writes the human-readable log. Follow `OnStoreAppend` and `DoWatch` in the hub. | [Watch stream](wire-protocol.md#watch-stream), [queued notes](../scripts/test-queued-note.sh) |
| Human console | [pzchat](../src/pzchat.pas) handles input and the feed. [pzansi](../src/pzansi.pas) controls color and [pzbox](../src/pzbox.pas) formats terminal output. | [Console commands](cli.md#human-terminal-console), [group composition](../scripts/test-chat-group-compose.sh) |

## Terminal sessions and file exchange

* **Session creation and paste.** Start at `EnsureSessionReported` and
  `DeliverTmux` in [pztmux](../src/pztmux.pas). Check [preservation](../scripts/test-session-preservation.sh),
  [watchdog creation](../scripts/test-watchdog-session.sh),
  [session ownership](../scripts/test-session-user.sh) and
  [destructive-command exclusions](../scripts/test-no-destructive-tmux.sh).
* **Interactive terminal access.** [pzattach](../src/pzattach.pas) handles
  attachment to a team session. [pzshell](../src/pzshell.pas) handles a
  host login shell. Both use [pzpty](../src/pzpty.pas). Consult the
  [attach](cli.md#attach-a-raw-terminal-into-a-team) and
  [shell](cli.md#shell-a-login-shell-on-a-host) permission rules separately.
  Checks cover [PTY behavior](../scripts/test-pzpty.sh),
  [attach](../scripts/test-attach.sh), [routes](../scripts/test-attach-routes.sh),
  [trust](../scripts/test-attach-trust.sh), [shell](../scripts/test-shell.sh),
  [shell routes](../scripts/test-shell-routes.sh) and [shell trust](../scripts/test-shell-trust.sh).
* **Files.** In [tiza](../src/tiza.pas), `RunShareCli` uses a mounted
  directory. `RunPutCli` and `RunGetCli` use the bus and the hub's
  `HandlePut` and `HandleGet`. Check [pzshare](../src/pzshare.pas) for path
  and publication rules and [pzsha256](../src/pzsha256.pas) for digests.
  See [shared files](cli.md#shared-files), [chunking](wire-protocol.md#chunked-file-transfer)
  and the [symlink check](../scripts/test-pzshare-symlink.sh).

## Browser console

Start with [the HTTP contract](web-api.md) and [the console guide](web-console.md).
In [pzweb](../src/pzweb.pas), `TPzWebServer.Handle` dispatches HTTP requests
and `ServeFeed` bridges the watch stream. Follow the corresponding native
command in the hub when investigating authorization or durable state.

| Browser feature | Assets |
| --- | --- |
| Layout and navigation | [Page](../web/apps/index.html), [navigation](../web/apps/shell.js), [icon](../web/apps/favicon.svg) |
| Activity and records | [Feed](../web/apps/feed.js), [feed styles](../web/apps/feed.css), [history](../web/apps/history.js), [inbox](../web/apps/inbox.js), [record styles](../web/apps/records.css) |
| Shared files | [Listing](../web/apps/files.js), [transfers and digest verification](../web/apps/transfer.js) |
| Organization and work | [Management](../web/apps/manage.js), [management styles](../web/apps/manage.css), [workflows](../web/apps/workflow.js), [workflow styles](../web/apps/workflow.css) |

Use the [readiness check](../scripts/test-pzweb-readiness.sh) and
[browser group check](../scripts/test-group-onblock-browser.sh) alongside
the [web integration matrix](testing.md#web-console-and-api).

## Build, installation and recovery

* [Configure](../configure) and the [Makefile](../Makefile) define the build.
  [CI](../.github/workflows/ci.yml) runs the public checks. The [test guide](testing.md)
  distinguishes the version smoke checks from isolated integration tests.
  The shell harnesses use [fixtures](../scripts/fixtures/) and Pascal
  test programs for [bootstrap](../scripts/bootstrap-layout-test.pas),
  [PTYs](../scripts/pzpty-test.pas) and [shared files](../scripts/pzshare-symlink-test.pas).
* The [installer](../scripts/install-service.sh) and [units](../systemd/)
  define service ownership. See the [installer check](../scripts/test-install-service.sh)
  and [supervision](operations.md#supervision). The [migration script](../scripts/migrate-to-system-layout.sh)
  and [retirement script](../scripts/retire-repo-runtime-conf.sh) have separate
  [migration](../scripts/test-migrate-release-layout.sh) and
  [retirement](../scripts/test-retire-repo-runtime-conf.sh) checks.
* For [backup](operations.md#backups) and [restore](operations.md#restore),
  follow `HandleBackup` in the hub and `RunBackupVerify` and `RunRestore`
  in tiza. For [fleet updates](operations.md#fleet-releases-and-updates),
  read [pzver](../src/pzver.pas), [pzupdate](../src/pzupdate.pas) and the
  hub's `HandleUpdate` and `HandleUpget`.

For historical changes use the [changelog](../CHANGELOG.md). The
[demonstration player](video.html) uses its own [script](video-player.js)
and [styles](video.css). The [publication rules](../CONTRIBUTING.md)
require synthetic examples and keep operational records private.
