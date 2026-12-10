codeunit 50805 "Smart Cash Lifecycle Mgt."
{
    // Shared rules for the Smart Cash default lifecycle (rollover, penalty, recovery, blacklist, reminders).
    //
    // Days in arrears are counted from the disbursement date, for every loan; repayments do not restart
    // the count. Day 30: 7% rollover fee, unless the loan was already rolled over: it has two or more
    // Interest Due entries (the first is the loan's own interest, the second a rollover fee), however and
    // whenever it was charged. Day 60: 20% penalty on the balance and recovery from the member's
    // deposits, for every loan with a balance.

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

    /// <summary>
    /// Journal batch the lifecycle report builds its lines in. It is separate from the users' own
    /// batches, so clearing it never deletes anyone's other journal lines.
    /// </summary>
    procedure LifecycleBatchName(): Code[10]
    begin
        exit('SMARTCASH');
    end;


    /// <summary>
    /// Creates the batch in the template if it does not exist. The batch has no number series, because the
    /// Smart Cash reports set their own document numbers.
    /// </summary>
    procedure EnsureJournalBatch(TemplateName: Code[10]; BatchName: Code[10]; BatchDescription: Text[100])
    var
        GenJournalBatch: Record "Gen. Journal Batch";
    begin
        if GenJournalBatch.Get(TemplateName, BatchName) then begin
            if (GenJournalBatch."No. Series" <> '') or (GenJournalBatch."Posting No. Series" <> '') then begin
                GenJournalBatch."No. Series" := '';
                GenJournalBatch."Posting No. Series" := '';
                GenJournalBatch.Modify();
            end;
            exit;
        end;
        GenJournalBatch.Init();
        GenJournalBatch."Journal Template Name" := TemplateName;
        GenJournalBatch.Name := BatchName;
        GenJournalBatch.Description := CopyStr(BatchDescription, 1, MaxStrLen(GenJournalBatch.Description));
        GenJournalBatch.Insert(true);
    end;

    procedure RolloverPeriodDays(): Integer
    begin
        exit(30);
    end;

    /// <summary>
    /// Rollover interest is charged at this percentage of the outstanding principal (default 7%).
    /// </summary>
    procedure RolloverInterestPercent(): Decimal
    var
        Setup: Record "Smart Cash Lifecycle Setup";
    begin
        if Setup.Get() then
            if Setup."Rollover Interest %" > 0 then
                exit(Setup."Rollover Interest %");
        exit(7);
    end;

    /// <summary>
    /// The arrears clock starts on the disbursement date, for every loan. Repayments do not restart it,
    /// and neither does the Lifecycle Restart Date of an earlier reset.
    /// </summary>
    procedure GetArrearsStartDate(Loan: Record Loans): Date
    begin
        exit(Loan."Disbursement Date");
    end;

    /// <summary>
    /// Number of Interest Due entries on the loan that are not reversed. One is the loan's own interest;
    /// a second one is a rollover fee.
    /// </summary>
    procedure CountInterestDueEntries(Loan: Record Loans): Integer
    var
        CustLedgerEntry: Record "Cust. Ledger Entry";
    begin
        CustLedgerEntry.SetRange("Loan No.", Loan."No.");
        if Loan."Loan Account" <> '' then
            CustLedgerEntry.SetRange("Customer No.", Loan."Loan Account");
        CustLedgerEntry.SetRange("Transaction Type", CustLedgerEntry."Transaction Type"::"Interest Due");
        CustLedgerEntry.SetRange(Reversed, false);
        exit(CustLedgerEntry.Count());
    end;

    /// <summary>
    /// True when the loan has already been rolled over: the lifecycle set its Rollover Date, or it has two
    /// or more Interest Due entries (rolled over before, or outside, the lifecycle).
    /// </summary>
    procedure IsRolledOver(Loan: Record Loans): Boolean
    begin
        if Loan."Rollover Date" <> 0D then
            exit(true);
        exit(CountInterestDueEntries(Loan) >= 2);
    end;

    /// <summary>
    /// True when the rollover fee is still to be charged at day 30 (the loan has not been rolled over).
    /// </summary>
    procedure RolloverFeeApplies(Loan: Record Loans): Boolean
    begin
        exit(not IsRolledOver(Loan));
    end;

    /// <summary>
    /// Latest date the member actually paid something into the loan, within the loan's Date Filter.
    /// Only payment transaction types count (Repayment, Interest/Penalty/Insurance/Ledger Fee Paid), so the
    /// charges the lifecycle posts (and their reversals) never restart the arrears clock. Payments are netted
    /// per day, and entries marked Reversed are ignored, so a reversed payment does not count.
    /// Returns 0D when nothing was paid.
    /// </summary>
    procedure GetLastPaymentDate(Loan: Record Loans): Date
    var
        DetCustLedgEntry: Record "Detailed Cust. Ledg. Entry";
        NetByDate: Dictionary of [Date, Decimal];
        PostingDate: Date;
        LastDate: Date;
    begin
        DetCustLedgEntry.SetRange("Loan No.", Loan."No.");
        if Loan."Loan Account" <> '' then
            DetCustLedgEntry.SetRange("Customer No.", Loan."Loan Account");
        DetCustLedgEntry.SetRange("Entry Type", DetCustLedgEntry."Entry Type"::"Initial Entry");
        DetCustLedgEntry.SetFilter("Transaction Type", '%1|%2|%3|%4|%5',
            DetCustLedgEntry."Transaction Type"::Repayment,
            DetCustLedgEntry."Transaction Type"::"Interest Paid",
            DetCustLedgEntry."Transaction Type"::"Penalty Paid",
            DetCustLedgEntry."Transaction Type"::"Insurance Paid",
            DetCustLedgEntry."Transaction Type"::"Ledger Fee Paid");
        if Loan.GetFilter("Date Filter") <> '' then
            DetCustLedgEntry.SetFilter("Posting Date", Loan.GetFilter("Date Filter"));
        DetCustLedgEntry.SetLoadFields("Posting Date", "Amount (LCY)", "Cust. Ledger Entry No.");
        if DetCustLedgEntry.FindSet() then
            repeat
                // A payment and its reversal (both marked Reversed) cancel out, whatever their dates.
                if not IsReversedEntry(DetCustLedgEntry."Cust. Ledger Entry No.") then
                    if NetByDate.ContainsKey(DetCustLedgEntry."Posting Date") then
                        NetByDate.Set(DetCustLedgEntry."Posting Date",
                            NetByDate.Get(DetCustLedgEntry."Posting Date") + DetCustLedgEntry."Amount (LCY)")
                    else
                        NetByDate.Add(DetCustLedgEntry."Posting Date", DetCustLedgEntry."Amount (LCY)");
            until DetCustLedgEntry.Next() = 0;
        foreach PostingDate in NetByDate.Keys() do
            if (NetByDate.Get(PostingDate) < 0) and (PostingDate > LastDate) then
                LastDate := PostingDate;
        exit(LastDate);
    end;

    local procedure IsReversedEntry(CustLedgerEntryNo: Integer): Boolean
    var
        CustLedgerEntry: Record "Cust. Ledger Entry";
    begin
        CustLedgerEntry.SetLoadFields(Reversed);
        if CustLedgerEntry.Get(CustLedgerEntryNo) then
            exit(CustLedgerEntry.Reversed);
        exit(false);
    end;

    #region Limit ladder

    // Smart Cash limit ladder: every qualifying member starts at 20,000. Three loans in a row, each for
    // the member's full limit and cleared on or before the due date (day 30, no rollover), move the limit
    // up 5,000, to at most 40,000. A late loan (cleared after the due date, rolled over, or still unpaid
    // past it) drops the member back to 20,000. A loan below the limit that is repaid on time neither
    // counts nor resets. Months without a loan do not break the run. The member's whole Smart Cash
    // history counts. The credit score engine still caps the result (deposit multiplier, product maximum).

    procedure LadderStartLimit(): Decimal
    begin
        exit(20000);
    end;

    procedure LadderStep(): Decimal
    begin
        exit(5000);
    end;

    procedure LadderMaxLimit(): Decimal
    begin
        exit(40000);
    end;

    procedure LadderLoansPerStep(): Integer
    begin
        exit(3);
    end;

    /// <summary>
    /// The member's Smart Cash limit on the ladder. OnTimeRun returns how many qualifying loans in a row
    /// count toward the next step (0 to LadderLoansPerStep - 1).
    /// </summary>
    procedure GetLadderLimit(MemberNo: Code[20]; var OnTimeRun: Integer): Decimal
    var
        Loan: Record Loans;
        Limit: Decimal;
    begin
        Limit := LadderStartLimit();
        OnTimeRun := 0;
        if MemberNo = '' then
            exit(Limit);

        Loan.SetCurrentKey("Disbursement Date");
        Loan.SetRange("Account No.", MemberNo);
        Loan.SetRange("Product Type", SmartCashProductCode());
        Loan.SetRange("Approval Status", Loan."Approval Status"::Posted);
        Loan.SetFilter("Disbursement Date", '<>%1', 0D);
        if Loan.FindSet() then
            repeat
                case LadderLoanResult(Loan) of
                    LadderLate():
                        begin
                            Limit := LadderStartLimit();
                            OnTimeRun := 0;
                        end;
                    LadderOnTime():
                        if Loan."Approved Amount" >= Limit then begin
                            OnTimeRun += 1;
                            if OnTimeRun >= LadderLoansPerStep() then begin
                                OnTimeRun := 0;
                                Limit += LadderStep();
                                if Limit > LadderMaxLimit() then
                                    Limit := LadderMaxLimit();
                            end;
                        end;
                // LadderPending (running, not yet due): no effect yet.
                end;
            until Loan.Next() = 0;
        exit(Limit);
    end;

    local procedure LadderOnTime(): Integer
    begin
        exit(1);
    end;

    local procedure LadderLate(): Integer
    begin
        exit(2);
    end;

    local procedure LadderPending(): Integer
    begin
        exit(3);
    end;

    /// <summary>
    /// On time: cleared on or before the due date (30 days after disbursement) and never rolled over.
    /// Late: rolled over, cleared after the due date, or still unpaid after it. Pending: running, not yet due.
    /// </summary>
    local procedure LadderLoanResult(Loan: Record Loans): Integer
    var
        DueDate: Date;
        ClearedOn: Date;
    begin
        DueDate := CalcDate(StrSubstNo('<%1D>', RolloverPeriodDays()), Loan."Disbursement Date");
        if IsRolledOver(Loan) then
            exit(LadderLate());
        Loan.SetRange("Date Filter");
        Loan.CalcFields("Outstanding Balance");
        if Loan."Outstanding Balance" > 0 then begin
            if Today() > DueDate then
                exit(LadderLate());
            exit(LadderPending());
        end;
        ClearedOn := GetLastPaymentDate(Loan);
        if (ClearedOn <> 0D) and (ClearedOn <= DueDate) then
            exit(LadderOnTime());
        exit(LadderLate());
    end;

    #endregion

    /// <summary>
    /// Date on which the loan rolls over (30 days after disbursement). Returns 0D when it cannot be determined,
    /// or when the loan has already been rolled over (no rollover fee to come).
    /// </summary>
    procedure GetRolloverDueDate(Loan: Record Loans): Date
    var
        StartDate: Date;
    begin
        if not RolloverFeeApplies(Loan) then
            exit(0D);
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
    /// Date on which the default penalty is applied (60 days after disbursement). Returns 0D when it cannot be determined.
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
    /// Days between the default penalty and recovering the balance from deposits (0 = the same run).
    /// </summary>
    procedure RecoveryDelayDays(): Integer
    begin
        exit(0);
    end;

    /// <summary>
    /// Date on which the balance is recovered from deposits: the penalty date plus RecoveryDelayDays.
    /// Returns 0D before a penalty.
    /// </summary>
    procedure GetRecoveryDueDate(Loan: Record Loans): Date
    begin
        if Loan."Penalty Applied Date" = 0D then
            exit(0D);
        exit(Loan."Penalty Applied Date" + RecoveryDelayDays());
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
            IsRolledOver(Loan) and (PenaltyDue <> 0D) and (AsAtDate >= PenaltyDue):
                SetStage(StagePenaltyDueTxt, 'Attention', StageTxt, StyleTxt);
            IsRolledOver(Loan):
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
