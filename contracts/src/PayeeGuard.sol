// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";

/// @title PayeeGuard
/// @notice Stablecoin invoices with on-chain Confirmation of Payee for Aevum Testnet (tUSD8).
/// @dev A merchant registers a human-readable payee name bound to their address. An invoice
///      snapshots that name. To pay, the payer must type the payee name they expect; the
///      contract only settles when the typed name matches the invoice AND the registry still
///      maps that name to the merchant. The amount is fixed by the invoice and enforced
///      exactly, invoices expire, and each invoice can be paid at most once.
///      This guards against the two most common stablecoin payment mistakes: paying the
///      wrong recipient and paying the wrong amount.
contract PayeeGuard {
    using SafeERC20 for IERC20;

    enum Status {
        None,
        Open,
        Paid,
        Cancelled
    }

    struct Invoice {
        address merchant;
        bytes32 nameHash;
        uint256 amount;
        uint64 expiresAt;
        Status status;
        address payer;
        uint64 paidAt;
    }

    IERC20 public immutable token;

    mapping(bytes32 nameHash => address account) public payeeByNameHash;
    mapping(address account => bytes32 nameHash) public nameHashOf;
    mapping(address account => string name) public nameOf;
    mapping(uint256 invoiceId => Invoice) private _invoices;

    uint256 public nextInvoiceId;

    event PayeeRegistered(address indexed account, string name);
    event InvoiceCreated(
        uint256 indexed invoiceId, address indexed merchant, bytes32 nameHash, uint256 amount, uint64 expiresAt
    );
    event InvoicePaid(uint256 indexed invoiceId, address indexed payer, address indexed merchant, uint256 amount);
    event InvoiceCancelled(uint256 indexed invoiceId, address indexed merchant);

    error ZeroAddress();
    error BadName();
    error NameTaken(bytes32 nameHash);
    error NotRegistered(address account);
    error ZeroAmount();
    error BadExpiry();
    error InvoiceNotOpen(uint256 invoiceId);
    error InvoiceExpired(uint256 invoiceId);
    error PayeeMismatch(uint256 invoiceId);
    error PayeeChanged(uint256 invoiceId);
    error NotMerchant(uint256 invoiceId);

    constructor(IERC20 token_) {
        if (address(token_) == address(0)) revert ZeroAddress();
        token = token_;
    }

    /// @notice Register (or change) the payee name bound to your address.
    /// @dev Names are unique across the registry. Changing your name frees the old one.
    ///      Invoices created under an old name can no longer be paid after a change,
    ///      because `payInvoice` re-checks the registry (see PayeeChanged).
    function registerPayee(string calldata name) external {
        bytes memory raw = bytes(name);
        if (raw.length < 3 || raw.length > 32) revert BadName();
        bytes32 nameHash = keccak256(raw);
        address current = payeeByNameHash[nameHash];
        if (current != address(0) && current != msg.sender) revert NameTaken(nameHash);

        bytes32 oldHash = nameHashOf[msg.sender];
        if (oldHash != bytes32(0) && oldHash != nameHash) {
            delete payeeByNameHash[oldHash];
        }
        payeeByNameHash[nameHash] = msg.sender;
        nameHashOf[msg.sender] = nameHash;
        nameOf[msg.sender] = name;
        emit PayeeRegistered(msg.sender, name);
    }

    /// @notice Create an invoice for an exact tUSD8 amount. Caller must be a registered payee.
    /// @param amount Exact amount in token base units (tUSD8 has 6 decimals).
    /// @param expiresAt Unix timestamp after which the invoice can no longer be paid.
    function createInvoice(uint256 amount, uint64 expiresAt) external returns (uint256 invoiceId) {
        bytes32 nameHash = nameHashOf[msg.sender];
        if (nameHash == bytes32(0)) revert NotRegistered(msg.sender);
        if (amount == 0) revert ZeroAmount();
        if (expiresAt <= block.timestamp) revert BadExpiry();

        invoiceId = ++nextInvoiceId;
        _invoices[invoiceId] = Invoice({
            merchant: msg.sender,
            nameHash: nameHash,
            amount: amount,
            expiresAt: expiresAt,
            status: Status.Open,
            payer: address(0),
            paidAt: 0
        });
        emit InvoiceCreated(invoiceId, msg.sender, nameHash, amount, expiresAt);
    }

    /// @notice Pay an invoice after confirming the payee name.
    /// @dev The payer approves this contract for the invoice amount first, then calls this
    ///      with the name they expect to pay. Settlement requires all of: invoice open,
    ///      not expired, typed name matches the invoice, and the registry still maps that
    ///      name to the merchant. The exact invoice amount moves payer -> merchant.
    function payInvoice(uint256 invoiceId, string calldata confirmedName) external {
        Invoice storage invoice = _invoices[invoiceId];
        if (invoice.status != Status.Open) revert InvoiceNotOpen(invoiceId);
        if (block.timestamp > invoice.expiresAt) revert InvoiceExpired(invoiceId);
        if (keccak256(bytes(confirmedName)) != invoice.nameHash) revert PayeeMismatch(invoiceId);
        if (payeeByNameHash[invoice.nameHash] != invoice.merchant) revert PayeeChanged(invoiceId);

        invoice.status = Status.Paid;
        invoice.payer = msg.sender;
        invoice.paidAt = uint64(block.timestamp);
        emit InvoicePaid(invoiceId, msg.sender, invoice.merchant, invoice.amount);
        token.safeTransferFrom(msg.sender, invoice.merchant, invoice.amount);
    }

    /// @notice Cancel an unpaid invoice. Only its merchant can cancel.
    function cancelInvoice(uint256 invoiceId) external {
        Invoice storage invoice = _invoices[invoiceId];
        if (invoice.merchant != msg.sender) revert NotMerchant(invoiceId);
        if (invoice.status != Status.Open) revert InvoiceNotOpen(invoiceId);
        invoice.status = Status.Cancelled;
        emit InvoiceCancelled(invoiceId, msg.sender);
    }

    function getInvoice(uint256 invoiceId) external view returns (Invoice memory) {
        return _invoices[invoiceId];
    }

    function isPaid(uint256 invoiceId) external view returns (bool) {
        return _invoices[invoiceId].status == Status.Paid;
    }

    /// @notice Resolve a payee name to its registered address (zero address if unregistered).
    function payeeAddress(string calldata name) external view returns (address) {
        return payeeByNameHash[keccak256(bytes(name))];
    }
}
