// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

/**
 * @title Medical Data Bounty Platform
 * @dev Smart contract for tokenizing medical data and managing research licenses with automated royalty distribution
 * @author Medical Data Bounty Platform Team
 */
contract MedicalDataBountyPlatform {
    
    // ============ State Variables ============
    
    struct MedicalDataNFT {
        uint256 tokenId;
        address patient;
        string dataHash; // IPFS hash of encrypted anonymized medical data
        string dataCategory; // e.g., "Cardiology", "Oncology", "Genomics"
        bool isActive;
        uint256 totalRoyaltiesEarned;
        uint256 licensePrice;
        uint256 mintTimestamp;
        uint256 licenseCount;
    }
    
    struct ResearchLicense {
        address researcher;
        uint256 tokenId;
        uint256 licenseFee;
        uint256 timestamp;
        string researchTitle;
        string institutionName;
        bool contributedToPublication;
        uint256 publicationRoyalty;
    }
    
    // Token management
    mapping(uint256 => MedicalDataNFT) public medicalDataRegistry;
    mapping(uint256 => ResearchLicense[]) public licenseHistory;
    mapping(address => uint256[]) public patientOwnedTokens;
    mapping(address => uint256) public patientTotalEarnings;
    
    // Platform settings
    uint256 public tokenCounter;
    uint256 public platformFeePercent = 5;
    uint256 public totalPlatformFees;
    address public platformOwner;
    
    // Access control
    mapping(address => bool) public verifiedResearchers;
    mapping(address => bool) public verifiedInstitutions;
    
    // ============ Events ============
    
    event DataNFTMinted(
        uint256 indexed tokenId, 
        address indexed patient, 
        string dataHash,
        string dataCategory,
        uint256 licensePrice
    );
    
    event DataLicensed(
        uint256 indexed tokenId, 
        address indexed researcher, 
        uint256 licenseFee,
        string researchTitle
    );
    
    event RoyaltyPaid(
        uint256 indexed tokenId, 
        address indexed patient, 
        uint256 amount,
        string royaltyType
    );
    
    event PublicationRecorded(
        uint256 indexed tokenId,
        address indexed researcher,
        uint256 royaltyAmount
    );
    
    event DataDeactivated(uint256 indexed tokenId, address indexed patient);
    
    event ResearcherVerified(address indexed researcher, bool status);
    
    // ============ Modifiers ============
    
    modifier onlyPlatformOwner() {
        require(msg.sender == platformOwner, "Only platform owner can call this");
        _;
    }
    
    modifier onlyPatient(uint256 _tokenId) {
        require(medicalDataRegistry[_tokenId].patient == msg.sender, "Not the data owner");
        _;
    }
    
    modifier validToken(uint256 _tokenId) {
        require(_tokenId > 0 && _tokenId <= tokenCounter, "Invalid token ID");
        require(medicalDataRegistry[_tokenId].isActive, "Data NFT is not active");
        _;
    }
    
    // ============ Constructor ============
    
    constructor() {
        platformOwner = msg.sender;
        tokenCounter = 0;
    }
    
    // ============ Core Functions ============
    
    /**
     * @dev Mint Medical Data as NFT
     * @param _dataHash IPFS hash of encrypted anonymized medical data
     * @param _dataCategory Category of medical data (e.g., "Cardiology")
     * @param _licensePrice Price in wei for licensing this data
     * @return tokenId The newly minted token ID
     */
    function mintMedicalDataNFT(
        string memory _dataHash, 
        string memory _dataCategory,
        uint256 _licensePrice
    ) public returns (uint256) {
        require(bytes(_dataHash).length > 0, "Data hash cannot be empty");
        require(bytes(_dataCategory).length > 0, "Data category cannot be empty");
        require(_licensePrice > 0, "License price must be greater than 0");
        
        tokenCounter++;
        uint256 newTokenId = tokenCounter;
        
        medicalDataRegistry[newTokenId] = MedicalDataNFT({
            tokenId: newTokenId,
            patient: msg.sender,
            dataHash: _dataHash,
            dataCategory: _dataCategory,
            isActive: true,
            totalRoyaltiesEarned: 0,
            licensePrice: _licensePrice,
            mintTimestamp: block.timestamp,
            licenseCount: 0
        });
        
        patientOwnedTokens[msg.sender].push(newTokenId);
        
        emit DataNFTMinted(newTokenId, msg.sender, _dataHash, _dataCategory, _licensePrice);
        return newTokenId;
    }
    
    /**
     * @dev License Medical Data for Research
     * @param _tokenId Token ID of the medical data NFT
     * @param _researchTitle Title of the research project
     * @param _institutionName Name of the research institution
     */
    function licenseMedicalData(
        uint256 _tokenId, 
        string memory _researchTitle,
        string memory _institutionName
    ) public payable validToken(_tokenId) {
        MedicalDataNFT storage data = medicalDataRegistry[_tokenId];
        require(msg.value >= data.licensePrice, "Insufficient license fee");
        require(msg.sender != data.patient, "Patient cannot license own data");
        require(bytes(_researchTitle).length > 0, "Research title required");
        
        // Calculate fees
        uint256 platformFee = (msg.value * platformFeePercent) / 100;
        uint256 patientRoyalty = msg.value - platformFee;
        
        // Transfer royalty to patient
        payable(data.patient).transfer(patientRoyalty);
        totalPlatformFees += platformFee;
        
        // Record license
        licenseHistory[_tokenId].push(ResearchLicense({
            researcher: msg.sender,
            tokenId: _tokenId,
            licenseFee: msg.value,
            timestamp: block.timestamp,
            researchTitle: _researchTitle,
            institutionName: _institutionName,
            contributedToPublication: false,
            publicationRoyalty: 0
        }));
        
        // Update stats
        data.licenseCount++;
        data.totalRoyaltiesEarned += patientRoyalty;
        patientTotalEarnings[data.patient] += patientRoyalty;
        
        emit DataLicensed(_tokenId, msg.sender, msg.value, _researchTitle);
        emit RoyaltyPaid(_tokenId, data.patient, patientRoyalty, "License Fee");
    }
    
    /**
     * @dev Pay Royalties for Publication Contribution
     * @param _tokenId Token ID of the medical data NFT
     * @param _licenseIndex Index of the license in the history array
     */
    function payPublicationRoyalty(
        uint256 _tokenId, 
        uint256 _licenseIndex
    ) public payable validToken(_tokenId) {
        require(_licenseIndex < licenseHistory[_tokenId].length, "Invalid license index");
        
        ResearchLicense storage license = licenseHistory[_tokenId][_licenseIndex];
        require(msg.sender == license.researcher, "Only the researcher can pay publication royalty");
        require(!license.contributedToPublication, "Royalty already paid for this publication");
        require(msg.value > 0, "Royalty amount must be greater than 0");
        
        MedicalDataNFT storage data = medicalDataRegistry[_tokenId];
        
        // Calculate fees
        uint256 platformFee = (msg.value * platformFeePercent) / 100;
        uint256 patientRoyalty = msg.value - platformFee;
        
        // Transfer royalty to patient
        payable(data.patient).transfer(patientRoyalty);
        totalPlatformFees += platformFee;
        
        // Update records
        license.contributedToPublication = true;
        license.publicationRoyalty = patientRoyalty;
        data.totalRoyaltiesEarned += patientRoyalty;
        patientTotalEarnings[data.patient] += patientRoyalty;
        
        emit PublicationRecorded(_tokenId, msg.sender, patientRoyalty);
        emit RoyaltyPaid(_tokenId, data.patient, patientRoyalty, "Publication Royalty");
    }
    
    // ============ Patient Management Functions ============
    
    /**
     * @dev Update license price for medical data NFT
     * @param _tokenId Token ID of the medical data NFT
     * @param _newPrice New license price in wei
     */
    function updateLicensePrice(uint256 _tokenId, uint256 _newPrice) 
        public 
        onlyPatient(_tokenId) 
        validToken(_tokenId) 
    {
        require(_newPrice > 0, "Price must be greater than 0");
        medicalDataRegistry[_tokenId].licensePrice = _newPrice;
    }
    
    /**
     * @dev Deactivate medical data NFT (patient can remove from marketplace)
     * @param _tokenId Token ID of the medical data NFT
     */
    function deactivateDataNFT(uint256 _tokenId) 
        public 
        onlyPatient(_tokenId) 
    {
        medicalDataRegistry[_tokenId].isActive = false;
        emit DataDeactivated(_tokenId, msg.sender);
    }
    
    /**
     * @dev Reactivate medical data NFT
     * @param _tokenId Token ID of the medical data NFT
     */
    function reactivateDataNFT(uint256 _tokenId) 
        public 
        onlyPatient(_tokenId) 
    {
        medicalDataRegistry[_tokenId].isActive = true;
    }
    
    // ============ View Functions ============
    
    /**
     * @dev Get all token IDs owned by a patient
     * @param _patient Address of the patient
     * @return Array of token IDs
     */
    function getPatientDataTokens(address _patient) public view returns (uint256[] memory) {
        return patientOwnedTokens[_patient];
    }
    
    /**
     * @dev Get license count for a specific token
     * @param _tokenId Token ID of the medical data NFT
     * @return Number of licenses issued
     */
    function getLicenseCount(uint256 _tokenId) public view returns (uint256) {
        return licenseHistory[_tokenId].length;
    }
    
    /**
     * @dev Get specific license details
     * @param _tokenId Token ID of the medical data NFT
     * @param _licenseIndex Index of the license
     * @return License details
     */
    function getLicenseDetails(uint256 _tokenId, uint256 _licenseIndex) 
        public 
        view 
        returns (ResearchLicense memory) 
    {
        require(_licenseIndex < licenseHistory[_tokenId].length, "Invalid license index");
        return licenseHistory[_tokenId][_licenseIndex];
    }
    
    /**
     * @dev Get total earnings for a patient
     * @param _patient Address of the patient
     * @return Total earnings in wei
     */
    function getPatientEarnings(address _patient) public view returns (uint256) {
        return patientTotalEarnings[_patient];
    }
    
    // ============ Admin Functions ============
    
    /**
     * @dev Update platform fee percentage
     * @param _newFeePercent New fee percentage (e.g., 5 for 5%)
     */
    function updatePlatformFee(uint256 _newFeePercent) public onlyPlatformOwner {
        require(_newFeePercent <= 20, "Fee cannot exceed 20%");
        platformFeePercent = _newFeePercent;
    }
    
    /**
     * @dev Verify researcher status
     * @param _researcher Address of the researcher
     * @param _status Verification status
     */
    function verifyResearcher(address _researcher, bool _status) public onlyPlatformOwner {
        verifiedResearchers[_researcher] = _status;
        emit ResearcherVerified(_researcher, _status);
    }
    
    /**
     * @dev Withdraw platform fees
     */
    function withdrawPlatformFees() public onlyPlatformOwner {
        uint256 balance = totalPlatformFees;
        totalPlatformFees = 0;
        payable(platformOwner).transfer(balance);
    }
    
    /**
     * @dev Transfer platform ownership
     * @param _newOwner Address of the new owner
     */
    function transferPlatformOwnership(address _newOwner) public onlyPlatformOwner {
        require(_newOwner != address(0), "Invalid address");
        platformOwner = _newOwner;
    }
    
    // ============ Fallback Functions ============
    
    receive() external payable {
        revert("Direct payments not accepted");
    }
    
    fallback() external payable {
        revert("Invalid function call");
    }
}
