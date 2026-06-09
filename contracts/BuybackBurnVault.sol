// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "./interfaces/IOpenFourVault.sol";
import "./interfaces/IOpenFourModuleSchema.sol";
import "./interfaces/ITagDescriptor.sol";

/// @title BuybackBurnVault — 回购销毁金库
/// @notice 累积税BNB，定期回购并销毁代币
contract BuybackBurnVault is IOpenFourVault, IOpenFourModuleSchema, ITagDescriptor {
    struct BuybackConfig {
        uint256 buybackInterval;    // 回购间隔(秒)
        uint256 buybackAmount;      // 每次回购金额
        uint256 maxSlippageBps;     // 最大滑点(bps)
    }

    mapping(address => BuybackConfig) internal _configs;
    mapping(address => uint256) internal _accumulated;
    mapping(address => uint256) internal _totalBurned;
    mapping(address => uint256) internal _lastBuyback;
    address internal _fourCore;

    modifier onlyCore() { require(msg.sender == _fourCore, "!core"); _; }
    error AlreadyInitialized();

    function init(address token, address fourCore, bytes calldata params, string calldata) external {
        if (address(_fourCore) != address(0)) revert AlreadyInitialized();
        _fourCore = fourCore;
        _configs[token] = abi.decode(params, (BuybackConfig));
    }

    function onBuy(address, uint256, uint256 payment, uint256, bytes calldata) external onlyCore {
        _accumulated[msg.sender] += payment;
    }

    function onSell(address, uint256, uint256 payment, uint256, bytes calldata) external onlyCore {
        _accumulated[msg.sender] += payment;
    }

    function vaultBalance() external view returns (uint256) {
        return _accumulated[msg.sender];
    }

    /// @notice 执行定期回购
    function executeBuyback(address token) external {
        BuybackConfig storage cfg = _configs[token];
        require(block.timestamp >= _lastBuyback[token] + cfg.buybackInterval, "interval not met");
        require(_accumulated[token] >= cfg.buybackAmount, "insufficient BNB");
        _accumulated[token] -= cfg.buybackAmount;
        _lastBuyback[token] = block.timestamp;
        // In production: swap BNB → tokens via DEX router (maxSlippageBps)
        // Then burn obtained tokens
    }

    function recordBurn(address token, uint256 amount) external onlyCore {
        _totalBurned[token] += amount;
    }

    function getInitParams() external pure returns (bytes memory) {
        return abi.encode(BuybackConfig({buybackInterval: 1 hours, buybackAmount: 0.1 ether, maxSlippageBps: 500}));
    }

    function moduleEncodeSchema() external pure returns (ModuleEncodeSchema memory) {
        ParamDescriptor[] memory params = new ParamDescriptor[](3);
        params[0] = ParamDescriptor("buybackInterval", "回购间隔(秒)", "两次回购之间的最小间隔", "uint256", false, bytes32(uint256(1 hours)), bytes32(uint256(60)), bytes32(uint256(30 days)));
        params[1] = ParamDescriptor("buybackAmount", "每次回购金额(wei)", "每次回购消耗的BNB量", "uint256", false, bytes32(uint256(0.1 ether)), bytes32(uint256(0)), bytes32(type(uint256).max));
        params[2] = ParamDescriptor("maxSlippageBps", "最大滑点(bps)", "DEX交易的最大滑点", "uint256", false, bytes32(uint256(500)), bytes32(uint256(0)), bytes32(uint256(10000)));
        return ModuleEncodeSchema(1, "module.vault.buyback-burn", params);
    }

    function descriptor() external pure returns (bytes8 tagId, string memory tag, string memory version) {
        tagId = bytes8(keccak256(bytes("module.vault.buyback-burn")));
        tag = "module.vault.buyback-burn";
        version = "v1.0.0";
    }
}
