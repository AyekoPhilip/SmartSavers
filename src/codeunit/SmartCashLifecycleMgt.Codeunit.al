codeunit 50805 "Smart Cash Lifecycle Mgt."
{
    // Shared rules for the Smart Cash default lifecycle (rollover, penalty, recovery, blacklist, reminders).

    var
        SmartCashProductTok: Label 'SMARTCASH', Locked = true;
        DepositRecoveryFilterTok: Label 'Deposit recovery*', Locked = true;
        StageClearedTxt: Label 'Cleared';
        StageCurrentTxt: Label 'Current';
        StageRolloverDueTxt: Label 'Rollover Due';
        StageRolledOverTxt: Label 'Rolled Over';
        StagePenaltyDueTxt: Label 'Rolled Over - Penalty Due';
        StageDefaultedTxt: Label 'Defaulted - Penalty Applied';
        StageRecoveryDueTxt: Label 'Defaulted - Deposit Recovery Due';
        StageRecoveredTxt: Label 'Defaulted - Recovered from Deposits';
        BlacklistedTxt: Label 'Blacklisted until %1', Comment = '%1 = date';
        NotBlacklistedTxt: Label 'Not Blacklisted';
        BlacklistedErr: Label 'Member %1 is blacklisted for %2 until %3 after defaulting on loan %4.', Comment = '%1 = member no., %2 = product, %3 = date, %4 = loan no.';

    procedure SmartCashProductCode(): Code[20]
    begin
        exit(SmartCashProductTok);
    end;

    procedure RolloverPeriodDays(): Integer
    begin
        exit(30);
    end;

    /// <summary>
    /// The arrears clock starts from the last repayment date, or the disbursement date when nothing has been repaid.
    /// </summary>
    procedure GetArrearsStartDate(Loan: Record Loans): Date
    begin
        if Loan."Last Pay Date" <> 0D then
            exit(Loan."Last Pay Date");
        exit(Loan."Disbursement Date");
    end;

    /// <summary>
    /// Date on which the loan rolls over (30 days after the arrears start). Returns 0D when it cannot be determined.
    /// </summary>
    procedure GetRolloverDueDate(Loan: Record Loans): Date
    var
        StartDate: Date;
    begin
        StartDate := GetArrearsStartDate(Loan);
        if StartDate = 0D then
            exit(0D);
        exit(CalcDate(StrSubstNo('<%1D>', RolloverPeriodDays()), StartDate));
    end;

    /// <summary>
    /// True when the member has a loan of this product whose facility blacklist has not yet expired on AsAtDate.
    /// </summary>
    procedure IsFacilityBlacklisted(MemberNo: Code[20]; ProductCode: Code[20]; AsAtDate: Date; var BlacklistedLoan: Record Loans): Boolean
    begin
        if (MemberNo = '') or (ProductCode = '') then
            exit(false);
        BlacklistedLoan.Reset();
        BlacklistedLoan.SetRange("Account No.", MemberNo);
        BlacklistedLoan.SetRange("Product Type", ProductCode);
        BlacklistedLoan.SetFilter("Facility Blacklist Until", '>=%1', AsAtDate);
        exit(BlacklistedLoan.FindLast());
    end;

    procedure BlacklistMessage(MemberNo: Code[20]; ProductCode: Code[20]; BlacklistedLoan: Record Loans): Text
    begin
        exit(StrSubstNo(BlacklistedErr, MemberNo, ProductCode, BlacklistedLoan."Facility Blacklist Until", BlacklistedLoan."No."));
    end;

    procedure CheckFacilityNotBlacklisted(MemberNo: Code[20]; ProductCode: Code[20])
    var
        BlacklistedLoan: Record Loans;
    begin
        if IsFacilityBlacklisted(MemberNo, ProductCode, Today, BlacklistedLoan) then
            Error(BlacklistMessage(MemberNo, ProductCode, BlacklistedLoan));
    end;

    /// <summary>
    /// Sets the date filter to AsAtDate and calculates the flowfields the lifecycle needs.
    /// Pass a copy of the loan, so the caller's own filters are left untouched.
    /// </summary>
    procedure PrepareLifecycleLoan(var Loan: Record Loans; AsAtDate: Date)
    begin
        Loan.SetRange("Date Filter", 0D, AsAtDate);
        Loan.CalcFields("Last Pay Date", "Outstanding Balance");
    end;

    /// <summary>
    /// Date on which the default penalty is applied (60 days after the arrears start). Returns 0D when it cannot be determined.
    /// </summary>
    procedure GetPenaltyDueDate(Loan: Record Loans): Date
    var
        StartDate: Date;
    begin
        StartDate := GetArrearsStartDate(Loan);
        if StartDate = 0D then
            exit(0D);
        exit(CalcDate('<60D>', StartDate));
    end;

    /// <summary>
    /// Date on which arrears are recovered from deposits (60 days after the penalty). Returns 0D before a penalty.
    /// </summary>
    procedure GetRecoveryDueDate(Loan: Record Loans): Date
    begin
        if Loan."Penalty Applied Date" = 0D then
            exit(0D);
        exit(CalcDate('<60D>', Loan."Penalty Applied Date"));
    end;

    procedure GetDaysInArrears(Loan: Record Loans; AsAtDate: Date): Integer
    var
        StartDate: Date;
    begin
        StartDate := GetArrearsStartDate(Loan);
        if (StartDate = 0D) or (AsAtDate <= StartDate) then
            exit(0);
        exit(AsAtDate - StartDate);
    end;

    /// <summary>
    /// Filters to the loan-account side of the deposit recovery postings. The deposit-account side
    /// carries the same loan no. and description, so it is excluded by customer no.
    /// </summary>
    procedure FilterDepositRecoveries(Loan: Record Loans; var CustLedgerEntry: Record "Cust. Ledger Entry")
    begin
        CustLedgerEntry.Reset();
        CustLedgerEntry.SetRange("Loan No.", Loan."No.");
        CustLedgerEntry.SetRange("Customer No.", Loan."Loan Account");
        CustLedgerEntry.SetRange("Transaction Type", CustLedgerEntry."Transaction Type"::Repayment);
        CustLedgerEntry.SetRange(Reversed, false);
        CustLedgerEntry.SetFilter(Description, DepositRecoveryFilterTok);
    end;

    procedure GetRecoveredFromDeposits(Loan: Record Loans): Decimal
    var
        CustLedgerEntry: Record "Cust. Ledger Entry";
        Total: Decimal;
    begin
        FilterDepositRecoveries(Loan, CustLedgerEntry);
        if CustLedgerEntry.FindSet() then
            repeat
                CustLedgerEntry.CalcFields("Amount (LCY)");
                Total -= CustLedgerEntry."Amount (LCY)";
            until CustLedgerEntry.Next() = 0;
        exit(Total);
    end;

    /// <summary>
    /// Where the loan is in the lifecycle on AsAtDate, with a page style for it. The loan must have been
    /// prepared with PrepareLifecycleLoan. RecoveredAmount is the result of GetRecoveredFromDeposits.
    /// </summary>
    procedure GetLifecycleStage(Loan: Record Loans; AsAtDate: Date; RecoveredAmount: Decimal; var StageTxt: Text; var StyleTxt: Text)
    var
        RolloverDue: Date;
        PenaltyDue: Date;
        RecoveryDue: Date;
    begin
        RolloverDue := GetRolloverDueDate(Loan);
        PenaltyDue := GetPenaltyDueDate(Loan);
        RecoveryDue := GetRecoveryDueDate(Loan);

        // Latest milestone wins.
        case true of
            (Loan."Outstanding Balance" <= 0) and (Loan."Disbursement Date" <> 0D):
                SetStage(StageClearedTxt, 'Favorable', StageTxt, StyleTxt);
            RecoveredAmount > 0:
                SetStage(StageRecoveredTxt, 'Unfavorable', StageTxt, StyleTxt);
            (RecoveryDue <> 0D) and (AsAtDate >= RecoveryDue):
                SetStage(StageRecoveryDueTxt, 'Unfavorable', StageTxt, StyleTxt);
            Loan."Default Date" <> 0D:
                SetStage(StageDefaultedTxt, 'Unfavorable', StageTxt, StyleTxt);
            (Loan."Rollover Date" <> 0D) and (PenaltyDue <> 0D) and (AsAtDate >= PenaltyDue):
                SetStage(StagePenaltyDueTxt, 'Attention', StageTxt, StyleTxt);
            Loan."Rollover Date" <> 0D:
                SetStage(StageRolledOverTxt, 'Ambiguous', StageTxt, StyleTxt);
            (RolloverDue <> 0D) and (AsAtDate >= RolloverDue):
                SetStage(StageRolloverDueTxt, 'Ambiguous', StageTxt, StyleTxt);
            else
                SetStage(StageCurrentTxt, 'Favorable', StageTxt, StyleTxt);
        end;
    end;

    procedure GetBlacklistStatus(Loan: Record Loans; AsAtDate: Date; var StatusTxt: Text; var StyleTxt: Text)
    begin
        if (Loan."Facility Blacklist Until" <> 0D) and (Loan."Facility Blacklist Until" >= AsAtDate) then begin
            StatusTxt := StrSubstNo(BlacklistedTxt, Loan."Facility Blacklist Until");
            StyleTxt := 'Unfavorable';
        end else begin
            StatusTxt := NotBlacklistedTxt;
            StyleTxt := 'Favorable';
        end;
    end;

    local procedure SetStage(Stage: Text; Style: Text; var StageTxt: Text; var StyleTxt: Text)
    begin
        StageTxt := Stage;
        StyleTxt := Style;
    end;

    // Hard guards: no new facility of a blacklisted product, whichever channel creates it.
    [EventSubscriber(ObjectType::Table, Database::Loans, 'OnBeforeInsertEvent', '', false, false)]
    local procedure BlockBlacklistedLoanOnInsert(var Rec: Record Loans; RunTrigger: Boolean)
    begin
        if Rec.IsTemporary() then
            exit;
        // A record that already carries a blacklist date is the defaulted loan itself (e.g. restored), not a new facility.
        if Rec."Facility Blacklist Until" <> 0D then
            exit;
        CheckFacilityNotBlacklisted(Rec."Account No.", Rec."Product Type");
    end;

    [EventSubscriber(ObjectType::Table, Database::"Loan Application", 'OnAfterValidateEvent', 'Product Type', false, false)]
    local procedure BlockBlacklistedApplicationOnProduct(var Rec: Record "Loan Application"; var xRec: Record "Loan Application"; CurrFieldNo: Integer)
    begin
        if Rec.IsTemporary() then
            exit;
        CheckFacilityNotBlacklisted(Rec."Account No.", Rec."Product Type");
    end;
}
