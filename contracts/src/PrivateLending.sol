// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {IERC20} from "forge-std/interfaces/IERC20.sol";

/// @title PrivateLending
/// @notice EVM prototype for private lending protocol (to be ported to Miden Assembly)
/// @dev This Solidity version demonstrates core logic; Miden version adds ZK privacy
contract PrivateLending {
    struct Pool {
        address token;
        uint256 totalDeposits;
        uint256 totalBorrowed;
        uint256 interestRateBps; // basis points per year
    }

    struct Position {
        uint256 deposited;
        uint256 borrowed;
        uint256 collateral;
        uint256 lastUpdate;
    }

    mapping(address => Pool) public pools;
    mapping(address => mapping(address => Position)) public positions; // user => token => position
    address public owner;

    uint256 constant YEAR = 365 days;
    uint256 constant MIN_COLLATERAL_RATIO = 15000; // 150% in bps

    event PoolCreated(address indexed token, uint256 interestRateBps);
    event Deposited(address indexed user, address indexed token, uint256 amount);
    event Borrowed(address indexed user, address indexed token, uint256 amount);
    event Repaid(address indexed user, address indexed token, uint256 amount);
    event Withdrawn(address indexed user, address indexed token, uint256 amount);

    constructor() { owner = msg.sender; }

    function createPool(address token, uint256 interestRateBps) external {
        require(pools[token].token == address(0), "pool exists");
        pools[token] = Pool(token, 0, 0, interestRateBps);
        emit PoolCreated(token, interestRateBps);
    }

    function deposit(address token, uint256 amount) external {
        require(pools[token].token != address(0), "no pool");
        IERC20(token).transferFrom(msg.sender, address(this), amount);
        pools[token].totalDeposits += amount;
        positions[msg.sender][token].deposited += amount;
        emit Deposited(msg.sender, token, amount);
    }

    function borrow(address token, uint256 amount, address collateralToken, uint256 collateralAmount) external {
        require(pools[token].token != address(0), "no pool");
        require(collateralAmount * 10000 / amount >= MIN_COLLATERAL_RATIO, "undercollateralized");
        require(pools[token].totalDeposits - pools[token].totalBorrowed >= amount, "insufficient liquidity");

        IERC20(collateralToken).transferFrom(msg.sender, address(this), collateralAmount);
        IERC20(token).transfer(msg.sender, amount);

        pools[token].totalBorrowed += amount;
        positions[msg.sender][token].borrowed += amount;
        positions[msg.sender][token].collateral += collateralAmount;
        positions[msg.sender][token].lastUpdate = block.timestamp;

        emit Borrowed(msg.sender, token, amount);
    }

    function repay(address token, uint256 amount) external {
        Position storage pos = positions[msg.sender][token];
        require(pos.borrowed >= amount, "overpay");

        IERC20(token).transferFrom(msg.sender, address(this), amount);
        pos.borrowed -= amount;
        pools[token].totalBorrowed -= amount;

        emit Repaid(msg.sender, token, amount);
    }

    function getUtilization(address token) external view returns (uint256) {
        Pool storage pool = pools[token];
        if (pool.totalDeposits == 0) return 0;
        return pool.totalBorrowed * 10000 / pool.totalDeposits;
    }
}
