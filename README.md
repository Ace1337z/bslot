wget -qO /tmp/slot-b.sh https://raw.githubusercontent.com/Ace1337z/bslot/aa4e206ec789c25c02319f65cfc029e6e18a1760/slot-b.sh && echo 'b689a869dd6459a65fcdb77e1e5143129803294995a6928950c9422ad7ab0b1a  /tmp/slot-b.sh' | sha256sum -c - && sh /tmp/slot-b.sh switch

wget -qO /tmp/slot-a.sh https://raw.githubusercontent.com/Ace1337z/bslot/6defa9016ba379b5e78568d4106b19d96e2243d0/slot-a.sh && echo 'ab6285b46fed12f427f7f6b4ed0d4951bd1512906aed1fe4103f917da42c408f  /tmp/slot-a.sh' | sha256sum -c - && sh /tmp/slot-a.sh switch
