report 50806 "Reverse Smart Cash Lifecycle"
{
    ApplicationArea = All;
    Caption = 'Reverse Smart Cash Lifecycle';
    UsageCategory = Tasks;
    ProcessingOnly = true;
    Permissions = tabledata "Cust. Ledger Entry" = rm;

    // Reverses what the Loan Default Lifecycle report posted on one date: the 30-day rollover interest,
    // the default penalty and the deposit recovery. Each original entry gets a counter-entry with the
    // document no. and posting date chosen on the request page, the same accounts, transaction type and
    // dimensions, and the description '<original description> (reversed)'. The original and the reversal
    // are then marked Reversed (and linked to each other), like a standard Business Central reversal.
    // The loan's lifecycle dates are cleared, so the Loan Default Lifecycle can post the correct amounts.
    //
    // The lines are built in a journal batch of their own (SC-REVERSE), so no other journal lines are deleted.

    dataset
    {
        dataitem(Loan; Loans)
        {
            RequestFilterFields = "No.", "Account No.";

            trigger OnPreDataItem()
            begin
                Loan.SetRange("Product Type", SmartCashMgt.SmartCashProductCode());
            end;

            trigger OnAfterGetRecord()
            var
                Product: Record "Product Factory";
                EntriesReversed: Integer;
                LoanTouched: Boolean;
            begin
                if "Loan Account" = '' then
                    CurrReport.Skip();
                if not Product.Get("Product Type") then
                    Clear(Product);

                if ReverseRollover then begin
                    EntriesReversed := ReverseEntries(StrSubstNo(RolloverDescTok, "No."), Product."Interest Account (G/L)", RolloverTotal);
                    if EntriesReversed > 0 then begin
                        RolloverCount += EntriesReversed;
                        LoanTouched := true;
                        if "Rollover Date" = OriginalDate then
                            "Rollover Date" := 0D;
                    end;
                end;

                if ReversePenalty then begin
                    EntriesReversed := ReverseEntries(StrSubstNo(PenaltyDescTok, "No."), Product."Penalty Paid Account", PenaltyTotal);
                    if EntriesReversed > 0 then begin
                        PenaltyCount += EntriesReversed;
                        LoanTouched := true;
                        if "Penalty Applied Date" = OriginalDate then begin
                            "Penalty Applied Date" := 0D;
                            if "Default Date" = OriginalDate then
                                "Default Date" := 0D;
                            "Facility Blacklist Until" := 0D;
                        end;
                    end;
                end;

                if ReverseRecovery then begin
                    EntriesReversed := ReverseEntries(StrSubstNo(RecoveryDescTok, "No."), '', RecoveryTotal);
                    if EntriesReversed > 0 then begin
                        RecoveryCount += EntriesReversed;
                        LoanTouched := true;
                    end;
                end;

                if LoanTouched then begin
                    Modify(true);
                    LoanCount += 1;
                end;
            end;
        }
    }

    requestpage
    {
        SaveValues = false;

        layout
        {
            area(Content)
            {
                group(Options)
                {
                    field(OriginalDate; OriginalDate)
                    {
                        ApplicationArea = All;
                        Caption = 'Reverse Entries Posted On';
                        ToolTip = 'Specifies the posting date of the lifecycle entries to reverse.';

                        trigger OnValidate()
                        begin
                            SetDefaults();
                        end;
                    }
                    field(ReversalDocNo; ReversalDocNo)
                    {
                        ApplicationArea = All;
                        Caption = 'Document No.';
                        ToolTip = 'Specifies the document number of the reversal entries.';
                        ShowMandatory = true;

                        trigger OnValidate()
                        begin
                            DocNoChanged := true;
                        end;
                    }
                    field(ReversalDate; ReversalDate)
                    {
                        ApplicationArea = All;
                        Caption = 'Posting Date';
                        ToolTip = 'Specifies the posting date of the reversal entries. It cannot be before the date of the entries being reversed.';
                        ShowMandatory = true;

                        trigger OnValidate()
                        begin
                            DateChanged := true;
                        end;
                    }
                    field(ReverseRollover; ReverseRollover)
                    {
                        ApplicationArea = All;
                        Caption = 'Reverse Rollover Interest';
                        ToolTip = 'Specifies whether to reverse the 30-day rollover interest and clear the loan''s Rollover Date.';
                    }
                    field(ReversePenalty; ReversePenalty)
                    {
                        ApplicationArea = All;
                        Caption = 'Reverse Default Penalty';
                        ToolTip = 'Specifies whether to reverse the default penalty and clear the loan''s penalty, default and blacklist dates.';
                    }
                    field(ReverseRecovery; ReverseRecovery)
                    {
                        ApplicationArea = All;
                        Caption = 'Reverse Deposit Recovery';
                        ToolTip = 'Specifies whether to reverse the recovery from share deposits, returning the money to the deposit accounts.';
                    }
                }
            }
        }

        trigger OnOpenPage()
        begin
            if OriginalDate = 0D then
                OriginalDate := CalcDate('<-1D>', Today());
            SetDefaults();
        end;
    }

    trigger OnInitReport()
    begin
        OriginalDate := CalcDate('<-1D>', Today());
        ReverseRollover := true;
        ReversePenalty := true;
        ReverseRecovery := true;
        SetDefaults();
    end;

    trigger OnPreReport()
    var
        UserTemplate: Record "Banking User Template";
        Setup: Record "Smart Cash Lifecycle Setup";
        GenJournalTemplate: Record "Gen. Journal Template";
        GenJournalBatch: Record "Gen. Journal Batch";
        TemplateUserId: Code[50];
    begin
        if OriginalDate = 0D then
            Error(NoDateErr);
        if ReversalDocNo = '' then
            Error(NoDocNoErr);
        if ReversalDate = 0D then
            Error(NoPostingDateErr);
        if ReversalDate < OriginalDate then
            Error(PostingDateBeforeErr, ReversalDate, OriginalDate);
        if not (ReverseRollover or ReversePenalty or ReverseRecovery) then
            Error(NothingSelectedErr);

        // The journal template comes from the user's own Automated Posting template, else the service
        // account's from the Smart Cash Lifecycle Setup. The batch is our own, so no other lines are touched.
        TemplateUserId := CopyStr(UserId(), 1, MaxStrLen(TemplateUserId));
        UserTemplate.SetRange("Account Type", UserTemplate."Account Type"::"Automated Posting");
        UserTemplate.SetRange("Account ID", TemplateUserId);
        if not UserTemplate.FindFirst() then begin
            if Setup.Get() then
                TemplateUserId := Setup."Posting Template User ID";
            UserTemplate.SetRange("Account ID", TemplateUserId);
            if (TemplateUserId = '') or not UserTemplate.FindFirst() then
                Error(NoTemplateErr, UserId());
        end;
        UserTemplate.TestField("Bills Template");
        JournalTemplate := UserTemplate."Bills Template";
        GenJournalTemplate.Get(JournalTemplate);
        GenJournalTemplate.TestField(Recurring, false);
        JournalBatch := SmartCashMgt.ReversalBatchName();
        SmartCashMgt.EnsureJournalBatch(JournalTemplate, JournalBatch, 'Smart Cash lifecycle reversals');
        GenJournalBatch.Get(JournalTemplate, JournalBatch);

        GenJournalLine.LockTable();
        GenJournalLine.SetRange("Journal Template Name", JournalTemplate);
        GenJournalLine.SetRange("Journal Batch Name", JournalBatch);
        GenJournalLine.DeleteAll(true); // Only leftovers of an earlier reversal run in SC-REVERSE.
        LineNo := 0;
    end;

    trigger OnPostReport()
    var
        GenJnlPostBatch: Codeunit "Gen. Jnl.-Post Batch";
    begin
        if not GenJournalLine.FindFirst() then begin
            if GuiAllowed() then
                Message(NothingFoundMsg, OriginalDate);
            exit;
        end;

        if GuiAllowed() then
            if not Confirm(ConfirmQst, false, OriginalDate, LoanCount,
                RolloverCount, RolloverTotal, PenaltyCount, PenaltyTotal, RecoveryCount, RecoveryTotal,
                ReversalDocNo, ReversalDate)
            then
                Error(''); // Rolls back the journal lines and the loan date changes.

        GenJnlPostBatch.SetSuppressCommit(true);
        GenJnlPostBatch.Run(GenJournalLine);
        MarkReversedEntries();

        if GuiAllowed() then
            Message(DoneMsg, OriginalDate, LoanCount, RolloverTotal, PenaltyTotal, RecoveryTotal, ReversalDocNo, ReversalDate);
    end;

    var
        GenJournalLine: Record "Gen. Journal Line";
        JournalPost: Codeunit "Journal Post Mngt.";
        SmartCashMgt: Codeunit "Smart Cash Lifecycle Mgt.";
        ReversedOriginals: List of [Integer];
        OriginalDate: Date;
        ReversalDate: Date;
        ReversalDocNo: Code[20];
        DocNoChanged: Boolean;
        DateChanged: Boolean;
        ReverseRollover: Boolean;
        ReversePenalty: Boolean;
        ReverseRecovery: Boolean;
        JournalTemplate: Code[10];
        JournalBatch: Code[10];
        LineNo: Integer;
        LoanCount: Integer;
        RolloverCount: Integer;
        PenaltyCount: Integer;
        RecoveryCount: Integer;
        RolloverTotal: Decimal;
        PenaltyTotal: Decimal;
        RecoveryTotal: Decimal;
        // Must match the descriptions the Loan Default Lifecycle report posts.
        RolloverDescTok: Label '30 day rollover interest - %1', Locked = true;
        PenaltyDescTok: Label 'Default penalty - %1', Locked = true;
        RecoveryDescTok: Label 'Deposit recovery - %1', Locked = true;
        ReversedSuffixTok: Label ' (reversed)', Locked = true;
        DocNoPrefixTok: Label 'REV', Locked = true;
        NoDateErr: Label 'Enter the posting date of the entries to reverse.';
        NoDocNoErr: Label 'Enter the document number for the reversal entries.';
        NoPostingDateErr: Label 'Enter the posting date for the reversal entries.';
        PostingDateBeforeErr: Label 'The reversal posting date %1 cannot be before %2, the date of the entries being reversed.', Comment = '%1 = reversal date, %2 = original date';
        NothingSelectedErr: Label 'Choose at least one of rollover interest, default penalty or deposit recovery to reverse.';
        NoTemplateErr: Label 'No automated posting setup exists for user %1, and no Posting Template User ID is set in the Smart Cash Lifecycle Setup.', Comment = '%1 = user ID';
        NoBalAccountErr: Label 'Cannot find the balancing account of ledger entry %1 (%2), so it cannot be reversed automatically.', Comment = '%1 = entry no., %2 = description';
        NothingFoundMsg: Label 'No Smart Cash lifecycle entries posted on %1 are left to reverse.', Comment = '%1 = date';
        ConfirmQst: Label 'Reverse the Smart Cash lifecycle entries posted on %1?\\Loans: %2\Rollover interest: %3 entries, total %4\Default penalties: %5 entries, total %6\Deposit recoveries: %7 entries, total %8\\The reversals are posted as document %9 on %10. Choose No to cancel without posting anything.', Comment = '%1 = original date, %2 = loans, %3/%5/%7 = entry counts, %4/%6/%8 = totals, %9 = document no., %10 = reversal date';
        DoneMsg: Label 'Reversed the lifecycle entries posted on %1 for %2 loan(s) as document %6 on %7.\Rollover interest: %3\Default penalties: %4\Deposit recoveries: %5\\To post the correct amounts, run Loan Default Lifecycle with As-at / Posting Date %7.', Comment = '%1 = original date, %2 = loans, %3/%4/%5 = totals, %6 = document no., %7 = reversal date';

    /// <summary>
    /// Defaults the document no. (REV + original date) and posting date (the original date), unless the user typed their own.
    /// </summary>
    local procedure SetDefaults()
    begin
        if OriginalDate = 0D then
            exit;
        if not DocNoChanged then
            ReversalDocNo := DocNoPrefixTok + Format(OriginalDate, 0, '<Year4><Month,2><Day,2>');
        if not DateChanged then
            ReversalDate := OriginalDate;
    end;

    /// <summary>
    /// Adds a counter-entry for each loan-account entry posted on OriginalDate with exactly OriginalDescription
    /// that has not been reversed yet. FallbackBalAccountNo (a G/L account) is used when the entry does not
    /// record its balancing account. Returns the number of entries reversed and adds their amounts to Total.
    /// </summary>
    local procedure ReverseEntries(OriginalDescription: Text[100]; FallbackBalAccountNo: Code[20]; var Total: Decimal): Integer
    var
        CustLedgerEntry: Record "Cust. Ledger Entry";
        AlreadyReversed: Integer;
        Skipped: Integer;
        ReversedCount: Integer;
    begin
        CustLedgerEntry.SetRange("Customer No.", Loan."Loan Account");
        CustLedgerEntry.SetRange("Loan No.", Loan."No.");
        CustLedgerEntry.SetRange("Posting Date", OriginalDate);
        CustLedgerEntry.SetRange(Reversed, false);

        // Reversals made by the first version of this report were not marked Reversed: skip as many
        // originals as there are such reversals on the same date.
        CustLedgerEntry.SetRange(Description, ReversalDescription(OriginalDescription));
        AlreadyReversed := CustLedgerEntry.Count();

        CustLedgerEntry.SetRange(Description, OriginalDescription);
        if CustLedgerEntry.FindSet() then
            repeat
                if Skipped < AlreadyReversed then
                    Skipped += 1
                else begin
                    CustLedgerEntry.CalcFields(Amount);
                    if CustLedgerEntry.Amount <> 0 then begin
                        AddReversalLine(CustLedgerEntry, OriginalDescription, FallbackBalAccountNo);
                        ReversedOriginals.Add(CustLedgerEntry."Entry No.");
                        Total += Abs(CustLedgerEntry.Amount);
                        ReversedCount += 1;
                    end;
                end;
            until CustLedgerEntry.Next() = 0;
        exit(ReversedCount);
    end;

    local procedure AddReversalLine(CustLedgerEntry: Record "Cust. Ledger Entry"; OriginalDescription: Text[100]; FallbackBalAccountNo: Code[20])
    var
        BalAccountType: Enum "Gen. Journal Account Type";
        BalAccountNo: Code[20];
    begin
        BalAccountType := CustLedgerEntry."Bal. Account Type";
        BalAccountNo := CustLedgerEntry."Bal. Account No.";
        if BalAccountNo = '' then
            FindBalancingAccount(CustLedgerEntry, FallbackBalAccountNo, BalAccountType, BalAccountNo);

        LineNo += 10000;
        JournalPost.PostJournal(JournalTemplate, JournalBatch, LineNo,
            Enum::"Gen. Journal Account Type"::Customer, ReversalDocNo,
            ReversalDescription(OriginalDescription), -CustLedgerEntry.Amount, CustLedgerEntry."Customer No.",
            ReversalDate, BalAccountType, BalAccountNo,
            CustLedgerEntry."Document No.", CustLedgerEntry."Global Dimension 1 Code",
            CustLedgerEntry."Global Dimension 2 Code", CustLedgerEntry."Transaction Type", Loan."No.",
            Loan."Group Code", '', Enum::"Gen. Journal Document Type"::" ", CustLedgerEntry."Currency Code",
            Enum::"Gen. Journal Document Type"::" ");
    end;

    /// <summary>
    /// For an entry without a recorded balancing account: the other customer entry of the same transaction
    /// (the deposit account, for a recovery), else the product's G/L account.
    /// </summary>
    local procedure FindBalancingAccount(CustLedgerEntry: Record "Cust. Ledger Entry"; FallbackBalAccountNo: Code[20]; var BalAccountType: Enum "Gen. Journal Account Type"; var BalAccountNo: Code[20])
    var
        OtherEntry: Record "Cust. Ledger Entry";
    begin
        if FindPartnerEntry(CustLedgerEntry, OtherEntry) then begin
            BalAccountType := BalAccountType::Customer;
            BalAccountNo := OtherEntry."Customer No.";
            exit;
        end;
        if FallbackBalAccountNo = '' then
            Error(NoBalAccountErr, CustLedgerEntry."Entry No.", CustLedgerEntry.Description);
        BalAccountType := BalAccountType::"G/L Account";
        BalAccountNo := FallbackBalAccountNo;
    end;

    /// <summary>
    /// After posting: marks each original and its reversal as Reversed and links them, on the loan account
    /// and, for a recovery, on the deposit account too. The lifecycle then ignores both of them.
    /// </summary>
    local procedure MarkReversedEntries()
    var
        OriginalEntry: Record "Cust. Ledger Entry";
        ReversalEntry: Record "Cust. Ledger Entry";
        OriginalPartner: Record "Cust. Ledger Entry";
        ReversalPartner: Record "Cust. Ledger Entry";
        OriginalEntryNo: Integer;
    begin
        foreach OriginalEntryNo in ReversedOriginals do
            if OriginalEntry.Get(OriginalEntryNo) then
                if FindReversalEntry(OriginalEntry, ReversalEntry) then begin
                    if FindPartnerEntry(OriginalEntry, OriginalPartner) and FindPartnerEntry(ReversalEntry, ReversalPartner) then
                        MarkPair(OriginalPartner, ReversalPartner);
                    MarkPair(OriginalEntry, ReversalEntry);
                end;
    end;

    local procedure FindReversalEntry(OriginalEntry: Record "Cust. Ledger Entry"; var ReversalEntry: Record "Cust. Ledger Entry"): Boolean
    var
        Found: Boolean;
        NoMore: Boolean;
    begin
        OriginalEntry.CalcFields(Amount);
        ReversalEntry.Reset();
        ReversalEntry.SetRange("Customer No.", OriginalEntry."Customer No.");
        ReversalEntry.SetRange("Loan No.", OriginalEntry."Loan No.");
        ReversalEntry.SetRange("Document No.", ReversalDocNo);
        ReversalEntry.SetRange("Posting Date", ReversalDate);
        ReversalEntry.SetRange(Description, ReversalDescription(OriginalEntry.Description));
        ReversalEntry.SetRange(Reversed, false);
        if not ReversalEntry.FindSet() then
            exit(false);
        repeat
            ReversalEntry.CalcFields(Amount);
            Found := ReversalEntry.Amount = -OriginalEntry.Amount;
            if not Found then
                NoMore := ReversalEntry.Next() = 0;
        until Found or NoMore;
        exit(Found);
    end;

    /// <summary>
    /// The other customer entry of the same posting (the deposit-account side of a deposit recovery).
    /// </summary>
    local procedure FindPartnerEntry(CustLedgerEntry: Record "Cust. Ledger Entry"; var PartnerEntry: Record "Cust. Ledger Entry"): Boolean
    begin
        PartnerEntry.Reset();
        PartnerEntry.SetRange("Transaction No.", CustLedgerEntry."Transaction No.");
        PartnerEntry.SetFilter("Customer No.", '<>%1', CustLedgerEntry."Customer No.");
        PartnerEntry.SetRange(Description, CustLedgerEntry.Description);
        PartnerEntry.SetRange(Reversed, false);
        exit(PartnerEntry.FindFirst());
    end;

    local procedure MarkPair(var OriginalEntry: Record "Cust. Ledger Entry"; var ReversalEntry: Record "Cust. Ledger Entry")
    begin
        OriginalEntry.Reversed := true;
        OriginalEntry."Reversed by Entry No." := ReversalEntry."Entry No.";
        OriginalEntry.Modify();
        ReversalEntry.Reversed := true;
        ReversalEntry."Reversed Entry No." := OriginalEntry."Entry No.";
        ReversalEntry.Modify();
    end;

    local procedure ReversalDescription(OriginalDescription: Text[100]): Text[100]
    begin
        exit(CopyStr(OriginalDescription + ReversedSuffixTok, 1, 100));
    end;
}
