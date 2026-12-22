import concurrent.futures
import socket
import struct
import sys
import urllib.request


def attribute(tag, name, value):
    return struct.pack(">BH", tag, len(name)) + name + struct.pack(">H", len(value)) + value


def request(port, operation, extra=(), document=b"", job=()):
    url = "ipp://127.0.0.1:%d/ipp/print/pc1" % port
    body = struct.pack(">BBHIB", 2, 0, operation, 1, 1)
    body += attribute(0x47, b"attributes-charset", b"utf-8")
    body += attribute(0x48, b"attributes-natural-language", b"en")
    body += attribute(0x45, b"printer-uri", url.encode())
    body += attribute(0x42, b"requesting-user-name", b"sara")
    for item in extra:
        body += attribute(*item)
    if job:
        body += b"\x02"
        for item in job:
            body += attribute(*item)
    body += b"\x03" + document
    post = urllib.request.Request(
        url.replace("ipp://", "http://"), body, {"Content-Type": "application/ipp"}
    )
    with urllib.request.urlopen(post, timeout=5) as reply:
        return reply.read()


def status(reply):
    return struct.unpack(">H", reply[2:4])[0]


def integer(reply, name):
    at = reply.find(struct.pack(">H", len(name)) + name)
    if at < 0:
        return None
    start = at + 2 + len(name) + 2
    return struct.unpack(">i", reply[start : start + 4])[0]


def check(ok, what):
    if not ok:
        sys.exit("ipp: " + what)


port, command, path = int(sys.argv[1]), sys.argv[2], sys.argv[3]
with open(path, "rb") as handle:
    data = handle.read()
two_copies = [(0x21, b"copies", struct.pack(">i", 2)), (0x44, b"media", b"om_100x50mm_100x50mm")]

if command == "attributes":
    reply = request(port, 0x000B)
    check(status(reply) == 0 and b"om_100x150mm_100x150mm" in reply, "printer attributes")
elif command == "print":
    reply = request(port, 0x0002, [(0x42, b"job-name", b"ipp-label")], data, two_copies)
    check(status(reply) == 0, "print-job status %x" % status(reply))
    print(integer(reply, b"job-id"))
elif command == "create-send":
    reply = request(port, 0x0005, [(0x42, b"job-name", b"two-steps")])
    check(status(reply) == 0, "create-job status %x" % status(reply))
    number = integer(reply, b"job-id")
    target = [(0x21, b"job-id", struct.pack(">i", number)), (0x22, b"last-document", b"\x01")]
    reply = request(port, 0x0006, target, data)
    check(status(reply) == 0, "send-document status %x" % status(reply))
    print(number)
elif command == "refused":
    reply = request(port, 0x0002, [(0x49, b"document-format", b"text/html")], data)
    check(status(reply) == 0x040A, "an unknown format was accepted")
elif command == "burst":
    raw = int(sys.argv[4])

    def over_raw(_):
        with socket.create_connection(("127.0.0.1", raw), timeout=30) as link:
            link.sendall(data)

    def over_ipp(_):
        check(status(request(port, 0x0002, document=data)) == 0, "a parallel print-job failed")

    with concurrent.futures.ThreadPoolExecutor(30) as pool:
        work = [pool.submit(over_raw if i % 2 else over_ipp, i) for i in range(30)]
        for item in work:
            item.result()
