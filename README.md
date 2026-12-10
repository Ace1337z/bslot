wget -qO /tmp/slot-b.sh https://raw.githubusercontent.com/Ace1337z/bslot/7f716d6a505f11086fcb260f0fcbc77a4080d439/slot-b.sh && echo 'baccd27971613de1414ba0cb8d8071b1ffc81949bd84b3c286b488746e04f8ae  /tmp/slot-b.sh' | sha256sum -c - && sh /tmp/slot-b.sh switch

wget -qO /tmp/slot-a.sh https://raw.githubusercontent.com/Ace1337z/bslot/7f716d6a505f11086fcb260f0fcbc77a4080d439/slot-a.sh && echo '4f85e3021b928d9fce705b8230ceb589709364aa492054ecd7960dc3395a64a3  /tmp/slot-a.sh' | sha256sum -c - && sh /tmp/slot-a.sh switch
