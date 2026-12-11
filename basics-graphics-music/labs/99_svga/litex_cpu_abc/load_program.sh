
sudo stty -F /dev/ttyUSB0 115200 cs8 -cstopb -parenb raw -echo -ixon -opost

sudo sh -c 'cat application/app/app_01_hello/app_01_hello.hex > /dev/ttyUSB0'