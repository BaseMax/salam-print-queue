# salam-print-queue

One label printer (GoDEX G500) on a Linux server, shared by the Windows and macOS computers on the same network or VPN. Every computer prints to the server, and the server prints the jobs one at a time, in arrival order.

Written in [Salam](https://github.com/SalamLang/Salam).

```
computer with the GoDEX driver --TCP 9100--> spq (Linux) --> CUPS --USB--> printer
computer with no driver        --IPP 8631--> spq
```

## What it does today

- Receives jobs on raw port 9100, the protocol of network printers.
- Is also a driverless IPP printer on port 8631, with your label sizes.
- Passes printer-language jobs to the printer unchanged; renders PDF, PostScript, PNG and JPEG through the CUPS driver.
- Keeps the queue on disk, so a restart loses nothing and sends nothing twice.
- Shows why the printer stopped (for example out of labels).
- Lists, cancels, retries, pauses and resumes jobs from the command line or a web dashboard.
- Takes files uploaded on the web dashboard.

Tested with a real CUPS in a container: the raw queue, documents through a generic label driver, `ipptool`'s IPP 1.1 and 2.0 tests (no failures, optional features skipped), and a CUPS client that added the IPP printer with `-m everywhere` and printed. Not yet tested with a GoDEX G500 or from a real Windows or macOS computer.

It is not a certified IPP Everywhere printer: `ipptool`'s `ipp-everywhere` test fails, because several optional-looking operations and attributes that profile requires are missing. For Windows, use the GoDEX driver on port 9100 first.

## Build

It needs a Salam compiler and standard library newer than 0.7.6, built from the `main` branch (for `net.ipp` and chunked request bodies), and the SQLite development package.

```sh
./build.sh
```

This builds the server as `spq`, the client tool as `spq-client` and the dashboard into `public/`. Set `SALAM` to use another compiler.

## Run

The printer must already print from the server through CUPS (`lpstat -p` lists it).

```sh
cp spq.example.ini spq.ini
./spq serve
```

Before real use, set `printer.name` in `spq.ini` to the queue name from `lpstat -p`, and `server.allow` to the address prefixes of your network or VPN.

`sudo ./spq --config /etc/spq.ini install` installs it as a system service. The generated unit has been checked, but not yet run under systemd.

| Command | Effect |
|---|---|
| `spq jobs` | latest jobs and their state |
| `spq print file.pdf` | queue a file on the server |
| `spq cancel ID` | cancel a waiting or printing job |
| `spq retry ID` | queue a finished job again |
| `spq pause`, `spq resume` | hold and continue the queue |

Pass the same `--config` to these commands as to the service.

## Dashboard

Set `web.password` in `spq.ini`, then open `http://print-server:8080` and sign in with any user name and that password. The dashboard is off while the password is empty. It uses plain HTTP, so use it only on your own network or through the VPN.

## Settings

| Key | Default | Meaning |
|---|---|---|
| `server.bind` | `0.0.0.0` | address to listen on |
| `server.port` | `9100` | raw printing port |
| `server.data_dir` | `spq-data` | queue database and job files, relative to the settings file |
| `server.allow` | empty (everyone) | comma separated address prefixes that may print |
| `server.idle_seconds` | `30` | drop a connection that stops sending |
| `server.max_job_mb` | `32` | largest accepted job |
| `server.keep_days` | `7` | how long done, canceled and failed jobs are kept; jobs that need attention stay |
| `printer.name` | empty (CUPS default) | CUPS printer to use |
| `printer.labels` | `100x150,100x100,100x50` | label sizes in millimetres offered over IPP, the first is the default |
| `ipp.port` | `8631` | driverless printing port, `0` turns it off |
| `web.port` | `8080` | dashboard port |
| `web.password` | empty (dashboard off) | dashboard password |
| `web.dir` | `public` | built dashboard files, relative to the settings file |

Ports 9100 and 8631 have no password, as on any network printer. Set `server.allow` and do not expose them to the internet. Over IPP, the user name and computer name shown for a job are what the client says they are.

## Add the printer on each computer

See [docs/install.md](docs/install.md).

## Tests

```sh
tests/queue.sh ./spq
```

It runs the server against a stand-in for `lp`, `lpstat` and `cancel`, so no printer is needed.
