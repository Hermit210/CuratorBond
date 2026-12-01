// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

/**
 * @title CuratorBond Public Protocol - Contract Template
 * @notice This template shows the structure all new contracts should follow
 * @dev Use this as a starting point for implementing:
 *      - CuratorRegistry.sol
 *      - VaultFactory.sol
 *      - PoolRegistry.sol
 *      - CuratorVaultShares.sol
 *      - CuratorBondTreasury.sol
 *      - SettlementKeeper.sol (if on-chain)
 */

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

/**
 * ════════════════════════════════════════════════════════════════════════════
 * TEMPLATE STRUCTURE
 * ════════════════════════════════════════════════════════════════════════════
 *
 * 1. License & Imports
 * 2. Contract Declaration
 * 3. Types & Structs
 * 4. State Variables
 * 5. Events
 * 6. Custom Errors
 * 7. Modifiers
 * 8. Constructor
 * 9. External Functions (Public API)
 * 10. Internal Functions (Helpers)
 * 11. View Functions (Getters)
 */

// ════════════════════════════════════════════════════════════════════════════
// 3. TYPES & STRUCTS
// ════════════════════════════════════════════════════════════════════════════

/// @notice Example struct - replace with actual contract's data
struct ExampleStruct {
    address account;
    uint256 value;
    uint256 timestamp;
    bool active;
}

// ════════════════════════════════════════════════════════════════════════════
// 4. STATE VARIABLES
// ════════════════════════════════════════════════════════════════════════════

contract ExampleContract is ReentrancyGuard {
    using SafeERC20 for IERC20;

    // ═══════════════════════════════════════════════════════════════════════
    // Immutable (set once in constructor, never change)
    // ═══════════════════════════════════════════════════════════════════════
    
    address public immutable owner;  // Or remove if permissionless
    uint256 public immutable createdAt;

    // ═══════════════════════════════════════════════════════════════════════
    // Mutable (can change, but protected)
    // ═══════════════════════════════════════════════════════════════════════
    
    mapping(address => ExampleStruct) public data;
    mapping(address => bool) public registered;
    address[] public allAddresses;

    // ═══════════════════════════════════════════════════════════════════════
    // Constants (never change, used in logic)
    // ═══════════════════════════════════════════════════════════════════════
    
    uint256 public constant MIN_VALUE = 1 ether;
    uint256 public constant MAX_VALUE = 1000 ether;

    // ════════════════════════════════════════════════════════════════════════
    // 5. EVENTS
    // ════════════════════════════════════════════════════════════════════════
    
    /// @notice Emitted when something happens
    /// @param account The account that triggered it
    /// @param value The value involved
    /// @param timestamp When it happened
    event ExampleEvent(address indexed account, uint256 value, uint256 timestamp);

    /// @notice Emitted when registration happens
    /// @param account Registered account
    /// @param data Associated data
    event Registered(address indexed account, ExampleStruct data);

    // ════════════════════════════════════════════════════════════════════════
    // 6. CUSTOM ERRORS (Gas-efficient vs require)
    // ════════════════════════════════════════════════════════════════════════
    
    error AlreadyRegistered();
    error NotRegistered();
    error ValueTooLow();
    error ValueTooHigh();
    error InvalidAddress();
    error Unauthorized();

    // ════════════════════════════════════════════════════════════════════════
    // 7. MODIFIERS (Access control, state checks)
    // ════════════════════════════════════════════════════════════════════════
    
    modifier onlyRegistered(address account) {
        if (!registered[account]) revert NotRegistered();
        _;
    }

    modifier valueInRange(uint256 value) {
        if (value < MIN_VALUE) revert ValueTooLow();
        if (value > MAX_VALUE) revert ValueTooHigh();
        _;
    }

    modifier nonZero(address account) {
        if (account == address(0)) revert InvalidAddress();
        _;
    }

    // ════════════════════════════════════════════════════════════════════════
    // 8. CONSTRUCTOR
    // ════════════════════════════════════════════════════════════════════════
    
    constructor() {
        owner = msg.sender;
        createdAt = block.timestamp;
        
        // Emit event for contract creation
        emit ExampleEvent(address(this), 0, block.timestamp);
    }

    // ════════════════════════════════════════════════════════════════════════
    // 9. EXTERNAL FUNCTIONS (Public API)
    // ════════════════════════════════════════════════════════════════════════

    /**
     * @notice Register with this contract
     * @param account Account to register
     * @param value Associated value
     * 
     * @dev Emits Registered event
     * @dev Reverts if already registered or value out of range
     * 
     * Requirements:
     *  - `account` must not be zero address
     *  - `account` must not be already registered
     *  - `value` must be in [MIN_VALUE, MAX_VALUE]
     */
    function register(address account, uint256 value) 
        external 
        nonReentrant 
        nonZero(account)
        valueInRange(value)
    {
        if (registered[account]) revert AlreadyRegistered();

        // Create struct
        ExampleStruct memory newData = ExampleStruct({
            account: account,
            value: value,
            timestamp: block.timestamp,
            active: true
        });

        // Store in mapping
        data[account] = newData;
        registered[account] = true;
        allAddresses.push(account);

        // Emit event
        emit Registered(account, newData);
    }

    /**
     * @notice Update value for registered account
     * @param account Account to update
     * @param newValue New value
     * 
     * @dev Only callable by account itself or owner
     * @dev Reverts if not registered or value out of range
     */
    function updateValue(address account, uint256 newValue) 
        external 
        onlyRegistered(account)
        valueInRange(newValue)
        nonReentrant
    {
        if (msg.sender != account && msg.sender != owner) revert Unauthorized();

        uint256 oldValue = data[account].value;
        data[account].value = newValue;
        data[account].timestamp = block.timestamp;

        emit ExampleEvent(account, newValue, block.timestamp);
    }

    /**
     * @notice Deactivate account (soft delete)
     * @param account Account to deactivate
     * 
     * @dev Keeps data, just marks as inactive
     * @dev Only callable by account itself or owner
     */
    function deactivate(address account) 
        external 
        onlyRegistered(account)
        nonReentrant
    {
        if (msg.sender != account && msg.sender != owner) revert Unauthorized();

        data[account].active = false;
    }

    // ════════════════════════════════════════════════════════════════════════
    // 10. INTERNAL FUNCTIONS (Helpers)
    // ════════════════════════════════════════════════════════════════════════

    /**
     * @notice Internal helper to validate account
     * @param account Account to validate
     * @return true if valid
     */
    function _isValidAccount(address account) internal pure returns (bool) {
        return account != address(0) && account != address(this);
    }

    /**
     * @notice Internal helper to calculate something
     * @param value Input value
     * @return result Calculated result
     */
    function _calculate(uint256 value) internal pure returns (uint256 result) {
        // Example: simple calculation
        result = value / 2;
    }

    // ════════════════════════════════════════════════════════════════════════
    // 11. VIEW FUNCTIONS (Getters, no state changes)
    // ════════════════════════════════════════════════════════════════════════

    /**
     * @notice Get account data
     * @param account Account to query
     * @return Account data struct
     * 
     * @dev Reverts if not registered
     */
    function getAccountData(address account) 
        external 
        view 
        onlyRegistered(account)
        returns (ExampleStruct memory)
    {
        return data[account];
    }

    /**
     * @notice Get all registered accounts
     * @return Array of all registered addresses
     * 
     * @dev Can be large; use pagination in frontend
     */
    function getAllAccounts() external view returns (address[] memory) {
        return allAddresses;
    }

    /**
     * @notice Get count of registered accounts
     * @return Number of registered accounts
     */
    function getAccountCount() external view returns (uint256) {
        return allAddresses.length;
    }

    /**
     * @notice Check if account is registered
     * @param account Account to check
     * @return true if registered and active
     */
    function isRegistered(address account) external view returns (bool) {
        return registered[account] && data[account].active;
    }

    // ════════════════════════════════════════════════════════════════════════
    // PATTERN: TOKEN TRANSFER SAFETY
    // ════════════════════════════════════════════════════════════════════════

    /**
     * @notice Safe transfer example (use for ERC20 transfers)
     * @param token Token to transfer
     * @param to Recipient
     * @param amount Amount to transfer
     */
    function _safeTransfer(IERC20 token, address to, uint256 amount) internal {
        require(to != address(0), "Invalid recipient");
        
        uint256 balanceBefore = token.balanceOf(address(this));
        token.safeTransfer(to, amount);
        uint256 balanceAfter = token.balanceOf(address(this));
        
        require(balanceBefore - balanceAfter == amount, "Transfer mismatch");
    }

    /**
     * @notice Safe transfer from (pull pattern)
     * @param token Token to transfer
     * @param from Sender
     * @param amount Amount to transfer
     */
    function _safeTransferFrom(IERC20 token, address from, uint256 amount) internal {
        require(from != address(0), "Invalid sender");
        
        uint256 balanceBefore = token.balanceOf(address(this));
        token.safeTransferFrom(from, address(this), amount);
        uint256 balanceAfter = token.balanceOf(address(this));
        
        require(balanceAfter - balanceBefore == amount, "TransferFrom mismatch");
    }

    // ════════════════════════════════════════════════════════════════════════
    // PATTERN: SHARE ACCOUNTING (For ERC4626 Wrapper)
    // ════════════════════════════════════════════════════════════════════════

    /**
     * @notice Calculate shares for deposit
     * @param depositValue Value being deposited (in USD WAD)
     * @param currentPoolValue Current pool value (in USD WAD)
     * @param totalShares Current total shares
     * @return shares Shares to issue to depositor
     */
    function _calculateSharesForDeposit(
        uint256 depositValue,
        uint256 currentPoolValue,
        uint256 totalShares
    ) internal pure returns (uint256 shares) {
        if (totalShares == 0) {
            // First depositor: shares = value
            shares = depositValue;
        } else {
            // Subsequent depositors: shares proportional to pool value
            // shares = (depositValue / currentPoolValue) * totalShares
            shares = (depositValue * totalShares) / currentPoolValue;
        }
    }

    /**
     * @notice Calculate pro-rata distribution
     * @param accountShares Account's shares
     * @param totalShares Total shares outstanding
     * @param totalAmount Total amount to distribute
     * @return amount Account's pro-rata share
     */
    function _calculateProRataAmount(
        uint256 accountShares,
        uint256 totalShares,
        uint256 totalAmount
    ) internal pure returns (uint256 amount) {
        // amount = (accountShares / totalShares) * totalAmount
        amount = (accountShares * totalAmount) / totalShares;
    }

    // ════════════════════════════════════════════════════════════════════════
    // PATTERN: REENTRANCY PREVENTION
    // ════════════════════════════════════════════════════════════════════════

    /**
     * @notice Any function that transfers funds should use nonReentrant
     * 
     * Pattern:
     *  function myFunction() external nonReentrant {
     *      // Update state first
     *      // Then transfer funds
     *  }
     */

    // ════════════════════════════════════════════════════════════════════════
    // PATTERN: EVENTS FOR STATE CHANGES
    // ════════════════════════════════════════════════════════════════════════

    /**
     * @notice Every state change should emit an event
     * 
     * Pattern:
     *  - Register: emit Registered(account, data)
     *  - Update: emit Updated(account, oldValue, newValue)
     *  - Delete: emit Deleted(account)
     *  - Transfer: emit Transfer(from, to, amount)
     */

    // ════════════════════════════════════════════════════════════════════════
    // PATTERN: INPUT VALIDATION
    // ════════════════════════════════════════════════════════════════════════

    /**
     * @notice All external functions should validate inputs
     * 
     * Checks:
     *  - Zero address: if (address == address(0)) revert InvalidAddress()
     *  - Value ranges: if (value < MIN || value > MAX) revert OutOfRange()
     *  - Permissions: if (msg.sender != owner) revert Unauthorized()
     *  - State: if (!registered[account]) revert NotRegistered()
     */
}

// ════════════════════════════════════════════════════════════════════════════
// USING THIS TEMPLATE
// ════════════════════════════════════════════════════════════════════════════
//
// 1. Copy this file to: src/YourContractName.sol
// 2. Replace ExampleContract with your contract name
// 3. Replace ExampleStruct with your data structures
// 4. Replace external/internal functions with your logic
// 5. Keep the structure (types, state, events, errors, modifiers, constructor)
// 6. Follow gas optimization patterns (emit events, use custom errors)
// 7. Add comprehensive comments for clarity
// 8. Verify no breaking changes to existing contracts
// 9. Write tests following test patterns in TECHNICAL_IMPLEMENTATION_SPEC.md
//
// Remember:
//  ✓ nonReentrant on all functions that transfer funds
//  ✓ SafeERC20 for token transfers
//  ✓ Emit events for all state changes
//  ✓ Validate all inputs
//  ✓ Custom errors (not require strings)
//  ✓ Immutable for constants
//  ✓ Internal helpers for complex logic
//  ✓ View functions for queries
//  ✓ Comments for clarity
//  ✓ Follow existing code style
//
// ════════════════════════════════════════════════════════════════════════════
