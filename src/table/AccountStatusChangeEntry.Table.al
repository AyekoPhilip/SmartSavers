table 50801 "Account Status Change Entry"
{
    Caption = 'Account Status Change Entry';
    DataClassification = CustomerContent;
    DrillDownPageId = "Account Status History";
    LookupPageId = "Account Status History";

    fields
    {
        field(1; "Entry No."; Integer)
        {
            Caption = 'Entry No.';
            AutoIncrement = true;
        }
        field(2; "Account No."; Code[20])
        {
            Caption = 'Account No.';
            TableRelation = if ("Account Type" = const(Savings)) "Account Banking"."No."
            else
            if ("Account Type" = const(Credit)) "Account Credit"."No.";
        }
        field(3; "Account Name"; Text[150])
        {
            Caption = 'Account Name';
        }
        field(4; "Member No."; Code[20])
        {
            Caption = 'Member No.';
        }
        field(5; "Old Status"; Enum "MemberStatus")
        {
            Caption = 'Old Status';
        }
        field(6; "New Status"; Enum "MemberStatus")
        {
            Caption = 'New Status';
        }
        field(7; Reason; Text[250])
        {
            Caption = 'Reason';
        }
        field(8; "Changed By"; Code[50])
        {
            Caption = 'Changed By';
            DataClassification = EndUserIdentifiableInformation;
        }
        field(9; "Changed At"; DateTime)
        {
            Caption = 'Changed At';
        }
        field(10; "Account Type"; Option)
        {
            // Savings = Account Banking (Savings Account Card), Credit = Account Credit (Account Card-Credit).
            Caption = 'Account Type';
            OptionMembers = Savings,Credit;
            OptionCaption = 'Savings,Credit';
        }
        field(11; "Old Blocked"; Enum "Vendor Blocked")
        {
            Caption = 'Old Blocked';
        }
        field(12; "New Blocked"; Enum "Vendor Blocked")
        {
            Caption = 'New Blocked';
        }
    }

    keys
    {
        key(PK; "Entry No.")
        {
            Clustered = true;
        }
        key(Account; "Account No.", "Changed At")
        {
        }
    }

    var
        NoPermissionErr: Label 'You do not have permission to change account status. Ask your administrator to give you the Account Status function in Status Change Permissions.';
        SameStatusErr: Label 'Account %1 is already %2.', Comment = '%1 = account no., %2 = status';
        ReasonRequiredErr: Label 'Enter the reason for changing the status.';
        BalanceNotZeroErr: Label 'Account %1 cannot be closed because its balance is %2. Transfer or withdraw the balance first.', Comment = '%1 = account no., %2 = balance';

    /// <summary>
    /// True when the user has the Account Status (or Administrator) function in Status Change Permissions.
    /// </summary>
    procedure CanChangeStatus(): Boolean
    var
        StatusChangePermissions: Record "Status Change Permissions";
    begin
        StatusChangePermissions.SetRange("User ID", UserId());
        StatusChangePermissions.SetFilter(Function, '%1|%2',
            StatusChangePermissions.Function::"Account Status", StatusChangePermissions.Function::Administrator);
        if not StatusChangePermissions.IsEmpty() then
            exit(true);
        StatusChangePermissions.SetRange(Function);
        StatusChangePermissions.SetRange("Function Extended", StatusChangePermissions."Function Extended"::"Account Status");
        exit(not StatusChangePermissions.IsEmpty());
    end;

    /// <summary>
    /// Changes a savings account's status and logs who changed it, when and why.
    /// </summary>
    procedure ChangeStatus(var AccountBanking: Record "Account Banking"; NewStatus: Enum "MemberStatus"; NewBlocked: Enum "Vendor Blocked"; NewReason: Text[250])
    begin
        AccountBanking.CalcFields(Balance);
        CheckChange(AccountBanking."No.", AccountBanking.Status, NewStatus, NewReason, AccountBanking.Balance);
        LogChange("Account Type"::Savings, AccountBanking."No.", AccountBanking.Name, AccountBanking."Member No.",
            AccountBanking.Status, NewStatus, AccountBanking.Blocked, NewBlocked, NewReason);

        AccountBanking.Status := NewStatus;
        AccountBanking.Blocked := NewBlocked;
        AccountBanking.Modify(true);
    end;

    /// <summary>
    /// Changes a credit account's status and logs who changed it, when and why.
    /// </summary>
    procedure ChangeCreditStatus(var AccountCredit: Record "Account Credit"; NewStatus: Enum "MemberStatus"; NewBlocked: Enum "Vendor Blocked"; NewReason: Text[250])
    begin
        AccountCredit.SetRange("Date Filter");
        AccountCredit.CalcFields("Balance (LCY)");
        CheckChange(AccountCredit."No.", AccountCredit.Status, NewStatus, NewReason, AccountCredit."Balance (LCY)");
        LogChange("Account Type"::Credit, AccountCredit."No.", AccountCredit.Name, AccountCredit."Member No.",
            AccountCredit.Status, NewStatus, AccountCredit.Blocked, NewBlocked, NewReason);

        AccountCredit.Status := NewStatus;
        AccountCredit.Blocked := NewBlocked;
        AccountCredit.Modify(true);
    end;

    local procedure CheckChange(AccountNo: Code[20]; OldStatus: Enum "MemberStatus"; NewStatus: Enum "MemberStatus"; NewReason: Text[250]; Balance: Decimal)
    begin
        if not CanChangeStatus() then
            Error(NoPermissionErr);
        if NewStatus = OldStatus then
            Error(SameStatusErr, AccountNo, OldStatus);
        if DelChr(NewReason, '<>', ' ') = '' then
            Error(ReasonRequiredErr);
        if (NewStatus = NewStatus::Closed) and (Balance <> 0) then
            Error(BalanceNotZeroErr, AccountNo, Balance);
    end;

    local procedure LogChange(AccountType: Option; AccountNo: Code[20]; AccountName: Text[150]; MemberNo: Code[20]; OldStatus: Enum "MemberStatus"; NewStatus: Enum "MemberStatus"; OldBlocked: Enum "Vendor Blocked"; NewBlocked: Enum "Vendor Blocked"; NewReason: Text[250])
    var
        Entry: Record "Account Status Change Entry";
    begin
        Entry.Init();
        Entry."Account Type" := AccountType;
        Entry."Account No." := AccountNo;
        Entry."Account Name" := AccountName;
        Entry."Member No." := MemberNo;
        Entry."Old Status" := OldStatus;
        Entry."New Status" := NewStatus;
        Entry."Old Blocked" := OldBlocked;
        Entry."New Blocked" := NewBlocked;
        Entry.Reason := NewReason;
        Entry."Changed By" := CopyStr(UserId(), 1, MaxStrLen(Entry."Changed By"));
        Entry."Changed At" := CurrentDateTime();
        Entry.Insert();
    end;
}
