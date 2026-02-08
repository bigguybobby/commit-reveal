// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";
import "../src/CommitReveal.sol";

contract CommitRevealTest is Test {
    CommitReveal cr;
    address alice = makeAddr("alice");
    address bob = makeAddr("bob");
    bytes32 aliceValue = bytes32(uint256(42));
    bytes32 bobValue = bytes32(uint256(99));
    bytes32 aliceSalt = bytes32(uint256(111));
    bytes32 bobSalt = bytes32(uint256(222));
    bytes32 aliceHash;
    bytes32 bobHash;

    function setUp() public {
        vm.warp(1000);
        cr = new CommitReveal();
        cr.createRound(1 hours, 1 hours);
        aliceHash = keccak256(abi.encodePacked(alice, aliceValue, aliceSalt));
        bobHash = keccak256(abi.encodePacked(bob, bobValue, bobSalt));
    }

    // ─── Create Round ────────────────────────────────────────────────
    function test_createRound() public view { assertEq(cr.roundCount(), 1); }
    function test_create_commitTooShort() public { vm.expectRevert("commit too short"); cr.createRound(30 seconds, 1 hours); }
    function test_create_revealTooShort() public { vm.expectRevert("reveal too short"); cr.createRound(1 hours, 30 seconds); }
    function test_create_notOwner() public { vm.prank(alice); vm.expectRevert("not owner"); cr.createRound(1 hours, 1 hours); }

    // ─── Commit ──────────────────────────────────────────────────────
    function test_commit() public {
        vm.prank(alice);
        cr.commit(0, aliceHash);
        assertTrue(cr.hasCommitted(0, alice));
    }

    function test_commit_zeroHash() public { vm.prank(alice); vm.expectRevert("zero hash"); cr.commit(0, bytes32(0)); }

    function test_commit_alreadyCommitted() public {
        vm.prank(alice); cr.commit(0, aliceHash);
        vm.prank(alice); vm.expectRevert("already committed"); cr.commit(0, aliceHash);
    }

    function test_commit_ended() public {
        vm.warp(block.timestamp + 1 hours);
        vm.prank(alice); vm.expectRevert("commit ended"); cr.commit(0, aliceHash);
    }

    // ─── Reveal ──────────────────────────────────────────────────────
    function test_reveal() public {
        vm.prank(alice); cr.commit(0, aliceHash);
        vm.warp(block.timestamp + 1 hours);
        vm.prank(alice); cr.reveal(0, aliceValue, aliceSalt);
        assertTrue(cr.hasRevealed(0, alice));
    }

    function test_reveal_hashMismatch() public {
        vm.prank(alice); cr.commit(0, aliceHash);
        vm.warp(block.timestamp + 1 hours);
        vm.prank(alice); vm.expectRevert("hash mismatch"); cr.reveal(0, bytes32(uint256(999)), aliceSalt);
    }

    function test_reveal_notCommitted() public {
        vm.warp(block.timestamp + 1 hours);
        vm.prank(alice); vm.expectRevert("not committed"); cr.reveal(0, aliceValue, aliceSalt);
    }

    function test_reveal_alreadyRevealed() public {
        vm.prank(alice); cr.commit(0, aliceHash);
        vm.warp(block.timestamp + 1 hours);
        vm.prank(alice); cr.reveal(0, aliceValue, aliceSalt);
        vm.prank(alice); vm.expectRevert("already revealed"); cr.reveal(0, aliceValue, aliceSalt);
    }

    function test_reveal_tooEarly() public {
        vm.prank(alice); cr.commit(0, aliceHash);
        vm.prank(alice); vm.expectRevert("commit not ended"); cr.reveal(0, aliceValue, aliceSalt);
    }

    function test_reveal_tooLate() public {
        vm.prank(alice); cr.commit(0, aliceHash);
        vm.warp(block.timestamp + 2 hours);
        vm.prank(alice); vm.expectRevert("reveal ended"); cr.reveal(0, aliceValue, aliceSalt);
    }

    // ─── Finalize ────────────────────────────────────────────────────
    function test_finalize() public {
        vm.prank(alice); cr.commit(0, aliceHash);
        vm.prank(bob); cr.commit(0, bobHash);
        vm.warp(block.timestamp + 1 hours);
        vm.prank(alice); cr.reveal(0, aliceValue, aliceSalt);
        vm.prank(bob); cr.reveal(0, bobValue, bobSalt);
        vm.warp(block.timestamp + 1 hours);
        cr.finalize(0);
        bytes32 result = cr.getResult(0);
        assertTrue(result != bytes32(0));
    }

    function test_finalize_noReveals() public { vm.warp(block.timestamp + 2 hours); vm.expectRevert("no reveals"); cr.finalize(0); }

    function test_finalize_alreadyFinalized() public {
        vm.prank(alice); cr.commit(0, aliceHash);
        vm.warp(block.timestamp + 1 hours);
        vm.prank(alice); cr.reveal(0, aliceValue, aliceSalt);
        vm.warp(block.timestamp + 1 hours);
        cr.finalize(0);
        vm.expectRevert("already finalized"); cr.finalize(0);
    }

    function test_finalize_revealNotEnded() public {
        vm.prank(alice); cr.commit(0, aliceHash);
        vm.warp(block.timestamp + 1 hours);
        vm.prank(alice); cr.reveal(0, aliceValue, aliceSalt);
        vm.expectRevert("reveal not ended"); cr.finalize(0);
    }

    // ─── Views ───────────────────────────────────────────────────────
    function test_getPhase_commit() public view { assertEq(uint256(cr.getPhase(0)), 0); }
    function test_getPhase_reveal() public { vm.warp(block.timestamp + 1 hours); assertEq(uint256(cr.getPhase(0)), 1); }
    function test_getPhase_ended() public { vm.warp(block.timestamp + 2 hours); assertEq(uint256(cr.getPhase(0)), 2); }
    function test_getResult_notFinalized() public { vm.expectRevert("not finalized"); cr.getResult(0); }
    function test_computeHash() public view { assertEq(cr.computeCommitHash(alice, aliceValue, aliceSalt), aliceHash); }
}
