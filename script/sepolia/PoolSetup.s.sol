// SPDX-License-Identifier: BUSL-1.1
pragma solidity 0.8.28;

import {Deployments} from "./Deployments.sol";

import {d18} from "../../src/misc/types/D18.sol";
import {CastLib} from "../../src/misc/libraries/CastLib.sol";

import {Hub} from "../../src/core/hub/Hub.sol";
import {Spoke} from "../../src/core/spoke/Spoke.sol";
import {PoolId} from "../../src/core/types/PoolId.sol";
import {AssetId} from "../../src/core/types/AssetId.sol";
import {AccountId} from "../../src/core/types/AccountId.sol";
import {HubRegistry} from "../../src/core/hub/HubRegistry.sol";
import {ShareClassId} from "../../src/core/types/ShareClassId.sol";
import {SpokeRegistry} from "../../src/core/spoke/SpokeRegistry.sol";
import {ShareClassManager} from "../../src/core/hub/ShareClassManager.sol";
import {IValuation} from "../../src/core/hub/interfaces/IValuation.sol";
import {IHubRequestManager} from "../../src/core/hub/interfaces/IHubRequestManager.sol";
import {ISpokeRegistry} from "../../src/core/spoke/interfaces/ISpokeRegistry.sol";
import {VaultUpdateKind, ManagerKind} from "../../src/core/messaging/libraries/MessageLib.sol";

import {OpsGuardian} from "../../src/admin/OpsGuardian.sol";

import {USD_ID} from "../../src/deployment/Currencies.sol";
import {SubsidyManager} from "../../src/utils/SubsidyManager.sol";
import {IShareTokenRegistrar} from "../../src/token/interfaces/IShareTokenRegistrar.sol";

import {Vm} from "forge-std/Vm.sol";
import "forge-std/Script.sol";

/// @notice Builds one pool on the protocol Launch deployed, with its signer, the ops safe, as the pool manager:
///         a share class whose token anyone not frozen can hold, USDC as the asset priced 1:1 to the pool
///         currency, an async ERC-7540 vault, and a share price of 1.
///
///         DEPLOYMENT_ID   the deployment Launch recorded
///         POOL_INDEX      the pool's number on the hub, defaults to 1
///         SUBSIDY         what pays the pool's cross-chain callbacks, defaults to 0.02 ether
///
///         forge script script/sepolia/PoolSetup.s.sol --sig 'createPool()' --rpc-url sepolia --private-key $PRIVATE_KEY --broadcast
contract PoolSetup is Script {
    using CastLib for *;

    /// @dev 6 decimals; anyone can `mint`, at most 1,000,000 USDC a call
    address internal constant USDC = 0x9b5Cd13b8eFbB58Dc25A05CF411D8056058aDFfF;

    uint128 internal constant GAS = 4_000_000;
    AccountId internal constant ASSET_ACCOUNT = AccountId.wrap(0x01);
    AccountId internal constant EQUITY_ACCOUNT = AccountId.wrap(0x02);
    AccountId internal constant LOSS_ACCOUNT = AccountId.wrap(0x03);
    AccountId internal constant GAIN_ACCOUNT = AccountId.wrap(0x04);

    string internal id;
    uint16 internal centrifugeId;
    PoolId internal poolId;
    ShareClassId internal scId;
    AssetId internal assetId;
    address internal vault;

    function createPool() external {
        id = vm.envString("DEPLOYMENT_ID");

        Hub hub = Hub(_addr("hub"));
        Spoke spoke = Spoke(_addr("spoke"));
        HubRegistry hubRegistry = HubRegistry(_addr("hubRegistry"));
        address registrar = _addr("shareTokenRegistrar");
        address requestManager = _addr("asyncRequestManager");

        centrifugeId = uint16(vm.parseJsonUint(vm.readFile(Deployments.protocolPath(id)), ".centrifugeId"));
        poolId = hubRegistry.poolId(centrifugeId, uint48(vm.envOr("POOL_INDEX", uint256(1))));
        scId = ShareClassManager(_addr("shareClassManager")).previewNextShareClassId(poolId);

        vm.startBroadcast();
        address me = msg.sender;

        OpsGuardian(_addr("opsGuardian")).createPool(poolId, me, USD_ID);
        hub.setPoolMetadata(poolId, bytes("Sepolia test pool"));
        hub.addShareClass(poolId, "Test Share", "TSHARE", bytes32(bytes8(poolId.raw())));
        hub.createAccount(poolId, ASSET_ACCOUNT, true);
        hub.createAccount(poolId, EQUITY_ACCOUNT, false);
        hub.createAccount(poolId, GAIN_ACCOUNT, false);
        hub.createAccount(poolId, LOSS_ACCOUNT, true);

        SubsidyManager(_addr("subsidyManager")).deposit{value: vm.envOr("SUBSIDY", uint256(0.02 ether))}(poolId);

        assetId = spoke.registerAsset{value: GAS}(centrifugeId, USDC, 0, me);

        hub.notifyPool{value: GAS}(poolId, centrifugeId, me);
        hub.notifyShareClass{value: GAS}(poolId, scId, centrifugeId, registrar.toBytes32(), "", 0, me);
        hub.managerCall(
            poolId,
            centrifugeId,
            registrar.toBytes32(),
            abi.encode(uint8(IShareTokenRegistrar.RegistrarCall.SetHook), scId, _addr("freezeOnlyHook")),
            0,
            0,
            me
        );

        hub.initializeHolding(poolId, scId, assetId, IValuation(_addr("identityValuation")), _accounts());
        hub.setRequestManager{value: GAS}(
            poolId, centrifugeId, IHubRequestManager(_addr("batchRequestManager")), requestManager.toBytes32(), me
        );
        hub.updateManager{value: GAS}(poolId, centrifugeId, ManagerKind.Spoke, requestManager.toBytes32(), true, me);
        hub.updateManager{value: GAS}(
            poolId, centrifugeId, ManagerKind.Adapter, _addr("batchRequestManager").toBytes32(), true, me
        );

        hub.updateSharePrice(poolId, scId, d18(1e18), uint64(block.timestamp));
        hub.notifySharePrice{value: GAS}(poolId, scId, centrifugeId, me);
        hub.notifyAssetPrice{value: GAS}(poolId, scId, assetId, me);

        vm.recordLogs();
        hub.updateVault{value: GAS}(
            poolId, scId, assetId, _addr("asyncVaultFactory").toBytes32(), VaultUpdateKind.DeployAndLink, "", 0, me
        );
        vault = _linkedVault();
        hub.managerCall(
            poolId,
            centrifugeId,
            registrar.toBytes32(),
            abi.encode(uint8(IShareTokenRegistrar.RegistrarCall.SetVault), scId, assetId.raw(), vault),
            0,
            0,
            me
        );

        vm.stopBroadcast();

        _record(SpokeRegistry(_addr("spokeRegistry")));
    }

    function _addr(string memory name) internal view returns (address) {
        return Deployments.protocolAddress(id, name);
    }

    function _accounts() internal pure returns (AccountId[4] memory accounts) {
        accounts[0] = ASSET_ACCOUNT;
        accounts[1] = EQUITY_ACCOUNT;
        accounts[2] = GAIN_ACCOUNT;
        accounts[3] = LOSS_ACCOUNT;
    }

    function _linkedVault() internal returns (address linked) {
        Vm.Log[] memory logs = vm.getRecordedLogs();
        for (uint256 i; i < logs.length; i++) {
            if (logs[i].topics[0] == ISpokeRegistry.LinkVault.selector) {
                (, linked) = abi.decode(logs[i].data, (uint256, address));
            }
        }
        require(linked != address(0), "vault not linked");
    }

    function _record(SpokeRegistry spokeRegistry) internal {
        if (!vm.isContext(VmSafe.ForgeContext.ScriptBroadcast) && !vm.isContext(VmSafe.ForgeContext.ScriptResume)) {
            return;
        }

        Deployments.write(
            Deployments.poolPath(id),
            string.concat(
                "{\"poolId\":\"",
                vm.toString(uint256(poolId.raw())),
                "\",\"shareClassId\":\"",
                vm.toString(scId.raw()),
                "\",\"assetId\":\"",
                vm.toString(uint256(assetId.raw())),
                "\",\"usdc\":\"",
                vm.toString(USDC),
                "\",\"vault\":\"",
                vm.toString(vault),
                "\",\"shareToken\":\"",
                vm.toString(address(spokeRegistry.shareToken(poolId, scId))),
                "\",\"manager\":\"",
                vm.toString(msg.sender),
                "\"}"
            )
        );
        console.log("Pool %s, share class %s", uint256(poolId.raw()), vm.toString(scId.raw()));
        console.log("Vault %s", vault);
    }
}
