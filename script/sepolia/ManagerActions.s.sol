// SPDX-License-Identifier: BUSL-1.1
pragma solidity 0.8.28;

import {PoolContext} from "./PoolContext.sol";

import {D18} from "../../src/misc/types/D18.sol";
import {CastLib} from "../../src/misc/libraries/CastLib.sol";

import {RequestId} from "../../src/core/types/RequestId.sol";

import {BatchRequestManagerCallLib} from "../../test/vaults/utils/BatchRequestManagerCallLib.sol";

import "forge-std/Script.sol";

/// @notice What a pool manager does between an investor's request and its claim, one step per call, signed
///         by whoever is a manager of the pool:
///
///         deposit: approveDeposits(assets) -> issueShares() -> notifyDeposit(investor)
///         redeem:  approveRedeems(shares)  -> revokeShares() -> notifyRedeem(investor)
///
///         forge script script/sepolia/ManagerActions.s.sol --sig 'approveDeposits(uint128)' 1000000 \
///             --rpc-url sepolia --private-key $KEY --broadcast
///
///         `notify*` is open to anyone.
contract ManagerActions is PoolContext {
    using CastLib for *;

    function approveDeposits(uint128 assets) external {
        _load();
        uint32 epoch = requestManager.nowDepositEpoch(poolId, scId, assetId);
        D18 price = hub.pricePoolPerAsset(poolId, scId, assetId);

        _call(BatchRequestManagerCallLib.approveDeposits(scId, assetId, epoch, assets, price, msg.sender), GAS);
    }

    function issueShares() external {
        _load();
        uint32 epoch = requestManager.nowIssueEpoch(poolId, scId, assetId);
        (D18 price,) = shareClassManager.pricePoolPerShare(poolId, scId);

        _call(BatchRequestManagerCallLib.issueShares(scId, assetId, epoch, price, 0, msg.sender), GAS);
    }

    function notifyDeposit(address investor) external {
        _load();
        vm.startBroadcast();
        requestManager.notifyDeposit{value: GAS}(
            poolId,
            scId,
            assetId,
            RequestId.wrap(uint256(investor.toBytes32())),
            requestManager.maxDepositClaims(poolId, scId, investor.toBytes32(), assetId),
            msg.sender
        );
        vm.stopBroadcast();
    }

    function approveRedeems(uint128 shares) external {
        _load();
        uint32 epoch = requestManager.nowRedeemEpoch(poolId, scId, assetId);
        D18 price = hub.pricePoolPerAsset(poolId, scId, assetId);

        _call(BatchRequestManagerCallLib.approveRedeems(scId, assetId, epoch, shares, price), 0);
    }

    function revokeShares() external {
        _load();
        uint32 epoch = requestManager.nowRevokeEpoch(poolId, scId, assetId);
        (D18 price,) = shareClassManager.pricePoolPerShare(poolId, scId);

        _call(BatchRequestManagerCallLib.revokeShares(scId, assetId, epoch, price, 0, msg.sender), GAS);
    }

    function notifyRedeem(address investor) external {
        _load();
        vm.startBroadcast();
        requestManager.notifyRedeem{value: GAS}(
            poolId,
            scId,
            assetId,
            RequestId.wrap(uint256(investor.toBytes32())),
            requestManager.maxRedeemClaims(poolId, scId, investor.toBytes32(), assetId),
            msg.sender
        );
        vm.stopBroadcast();
    }

    function _call(bytes memory payload, uint256 value) internal {
        vm.startBroadcast();
        hub.managerCall{value: value}(
            poolId, centrifugeId, address(requestManager).toBytes32(), payload, 0, value, msg.sender
        );
        vm.stopBroadcast();
    }
}
