wget -qO /tmp/slot-b.sh https://raw.githubusercontent.com/Ace1337z/bslot/4b93549c8b2157942ac5cb56e16b07927cbfdd3f/slot-b.sh && echo '7fcf2d8d50e196d46712d777e728f7397540426bad6ac50af28a7546d659ca84  /tmp/slot-b.sh' | sha256sum -c - && sh /tmp/slot-b.sh switch

wget -qO /tmp/slot-a.sh https://raw.githubusercontent.com/Ace1337z/bslot/4b93549c8b2157942ac5cb56e16b07927cbfdd3f/slot-a.sh && echo '00d6957a02df58b769cc6679af09e30139ba517bfbbe614bdbc346f1be1d0e27  /tmp/slot-a.sh' | sha256sum -c - && sh /tmp/slot-a.sh switch
