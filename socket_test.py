import socket, struct


print('Starting')

sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
packet = struct.pack('<fffIffff', 100.0, 0.5, 0.0, 1, 0.5, -0.3, 0.0, 0.0)
sock.sendto(packet, ('127.0.0.1', 12000))

print('Sent')
