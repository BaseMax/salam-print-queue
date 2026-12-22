# salam-print-queue

One label printer (GoDEX G500) on a Linux server, shared by the Windows and macOS computers on the same network or VPN. Every computer prints to the server, and the server prints the jobs one at a time, in arrival order.

Written in [Salam](https://github.com/SalamLang/Salam).

```
computer with the GoDEX driver --TCP 9100--> spq (Linux) --> CUPS --USB--> printer
```

## What it does today

- Receives jobs on raw port 9100, the protocol of network printers.
- Passes printer-language jobs to the printer unchanged; renders PDF, PostScript, PNG and JPEG through the CUPS driver.
- Keeps the queue on disk, so a restart loses nothing and sends nothing twice.
- Shows why the printer stopped (for example out of labels).
- Lists, cancels, retries, pauses and resumes jobs from the command line or a web dashboard.
- Takes files uploaded on the web dashboard.

Tested with a real CUPS in a container (raw queue, and a generic label driver for documents). Not yet tested with a GoDEX G500 or from a real Windows or macOS computer.

Not built yet: driverless IPP printing.

## Build

It needs a Salam compiler and standard library newer than 0.7.6, built from the `main` branch, and the SQLite development package.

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
| `web.port` | `8080` | dashboard port |
| `web.password` | empty (dashboard off) | dashboard password |
| `web.dir` | `public` | built dashboard files, relative to the settings file |

Port 9100 has no password, as on any network printer. Set `server.allow` and do not expose the port to the internet.

## Add the printer on each computer

See [docs/install.md](docs/install.md).

## Tests

```sh
tests/queue.sh ./spq
```

It runs the server against a stand-in for `lp`, `lpstat` and `cancel`, so no printer is needed.
