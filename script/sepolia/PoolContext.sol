// SPDX-License-Identifier: BUSL-1.1
pragma solidity 0.8.28;

import {Deployments} from "./Deployments.sol";

import {Hub} from "../../src/core/hub/Hub.sol";
import {PoolId} from "../../src/core/types/PoolId.sol";
import {AssetId} from "../../src/core/types/AssetId.sol";
import {ShareClassId} from "../../src/core/types/ShareClassId.sol";
import {ShareClassManager} from "../../src/core/hub/ShareClassManager.sol";

import {BatchRequestManager} from "../../src/vaults/BatchRequestManager.sol";

import "forge-std/Script.sol";

/// @notice What every script after PoolSetup needs: the deployment, and the pool it built, read back from
///         the records the earlier scripts wrote. DEPLOYMENT_ID names the deployment.
abstract contract PoolContext is Script {
    uint128 internal constant GAS = 4_000_000;

    string internal id;
    uint16 internal centrifugeId;
    PoolId internal poolId;
    ShareClassId internal scId;
    AssetId internal assetId;
    address internal vault;
    address internal usdc;
    address internal shareToken;

    Hub internal hub;
    BatchRequestManager internal requestManager;
    ShareClassManager internal shareClassManager;

    function _load() internal {
        id = vm.envString("DEPLOYMENT_ID");

        string memory protocol = vm.readFile(Deployments.protocolPath(id));
        string memory pool = vm.readFile(Deployments.poolPath(id));

        centrifugeId = uint16(vm.parseJsonUint(protocol, ".centrifugeId"));
        poolId = PoolId.wrap(uint64(vm.parseJsonUint(pool, ".poolId")));
        scId = ShareClassId.wrap(bytes16(vm.parseJsonBytes(pool, ".shareClassId")));
        assetId = AssetId.wrap(uint128(vm.parseJsonUint(pool, ".assetId")));
        vault = vm.parseJsonAddress(pool, ".vault");
        usdc = vm.parseJsonAddress(pool, ".usdc");
        shareToken = vm.parseJsonAddress(pool, ".shareToken");

        hub = Hub(Deployments.protocolAddress(id, "hub"));
        requestManager = BatchRequestManager(Deployments.protocolAddress(id, "batchRequestManager"));
        shareClassManager = ShareClassManager(Deployments.protocolAddress(id, "shareClassManager"));
    }
}
