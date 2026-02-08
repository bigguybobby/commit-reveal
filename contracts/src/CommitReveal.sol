// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// @title CommitReveal — Generic commit-reveal for randomness, auctions, voting
contract CommitReveal {
    enum Phase { Commit, Reveal, Ended }

    struct Round {
        uint256 commitDeadline;
        uint256 revealDeadline;
        uint256 commitCount;
        uint256 revealCount;
        bytes32 combinedHash;
        bool finalized;
    }

    address public owner;
    uint256 public roundCount;
    mapping(uint256 => Round) public rounds;
    mapping(uint256 => mapping(address => bytes32)) public commits;
    mapping(uint256 => mapping(address => bytes32)) public reveals;
    mapping(uint256 => mapping(address => bool)) public hasCommitted;
    mapping(uint256 => mapping(address => bool)) public hasRevealed;

    event RoundCreated(uint256 indexed id, uint256 commitDeadline, uint256 revealDeadline);
    event Committed(uint256 indexed id, address indexed user);
    event Revealed(uint256 indexed id, address indexed user, bytes32 value);
    event Finalized(uint256 indexed id, bytes32 result);

    modifier onlyOwner() { require(msg.sender == owner, "not owner"); _; }

    constructor() { owner = msg.sender; }

    function createRound(uint256 _commitDuration, uint256 _revealDuration) external onlyOwner returns (uint256 id) {
        require(_commitDuration >= 1 minutes, "commit too short");
        require(_revealDuration >= 1 minutes, "reveal too short");

        id = roundCount++;
        uint256 commitDl = block.timestamp + _commitDuration;
        rounds[id] = Round(commitDl, commitDl + _revealDuration, 0, 0, bytes32(0), false);
        emit RoundCreated(id, commitDl, commitDl + _revealDuration);
    }

    function commit(uint256 _roundId, bytes32 _hash) external {
        Round storage r = rounds[_roundId];
        require(r.commitDeadline > 0, "no round");
        require(block.timestamp < r.commitDeadline, "commit ended");
        require(!hasCommitted[_roundId][msg.sender], "already committed");
        require(_hash != bytes32(0), "zero hash");

        commits[_roundId][msg.sender] = _hash;
        hasCommitted[_roundId][msg.sender] = true;
        r.commitCount++;
        emit Committed(_roundId, msg.sender);
    }

    function reveal(uint256 _roundId, bytes32 _value, bytes32 _salt) external {
        Round storage r = rounds[_roundId];
        require(block.timestamp >= r.commitDeadline, "commit not ended");
        require(block.timestamp < r.revealDeadline, "reveal ended");
        require(hasCommitted[_roundId][msg.sender], "not committed");
        require(!hasRevealed[_roundId][msg.sender], "already revealed");

        bytes32 expected = keccak256(abi.encodePacked(msg.sender, _value, _salt));
        require(expected == commits[_roundId][msg.sender], "hash mismatch");

        reveals[_roundId][msg.sender] = _value;
        hasRevealed[_roundId][msg.sender] = true;
        r.revealCount++;
        r.combinedHash = keccak256(abi.encodePacked(r.combinedHash, _value));
        emit Revealed(_roundId, msg.sender, _value);
    }

    function finalize(uint256 _roundId) external {
        Round storage r = rounds[_roundId];
        require(r.commitDeadline > 0, "no round");
        require(block.timestamp >= r.revealDeadline, "reveal not ended");
        require(!r.finalized, "already finalized");
        require(r.revealCount > 0, "no reveals");

        r.finalized = true;
        emit Finalized(_roundId, r.combinedHash);
    }

    function getPhase(uint256 _roundId) external view returns (Phase) {
        Round storage r = rounds[_roundId];
        if (block.timestamp < r.commitDeadline) return Phase.Commit;
        if (block.timestamp < r.revealDeadline) return Phase.Reveal;
        return Phase.Ended;
    }

    function getResult(uint256 _roundId) external view returns (bytes32) {
        require(rounds[_roundId].finalized, "not finalized");
        return rounds[_roundId].combinedHash;
    }

    function computeCommitHash(address _sender, bytes32 _value, bytes32 _salt) external pure returns (bytes32) {
        return keccak256(abi.encodePacked(_sender, _value, _salt));
    }
}
