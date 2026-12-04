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
            TableRelation = "Account Banking"."No.";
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
    /// Changes the account's status and logs who changed it, when and why.
    /// </summary>
    procedure ChangeStatus(var AccountBanking: Record "Account Banking"; NewStatus: Enum "MemberStatus"; NewReason: Text[250])
    var
        Entry: Record "Account Status Change Entry";
    begin
        if not CanChangeStatus() then
            Error(NoPermissionErr);
        if NewStatus = AccountBanking.Status then
            Error(SameStatusErr, AccountBanking."No.", AccountBanking.Status);
        if DelChr(NewReason, '<>', ' ') = '' then
            Error(ReasonRequiredErr);
        if NewStatus = NewStatus::Closed then begin
            AccountBanking.CalcFields(Balance);
            if AccountBanking.Balance <> 0 then
                Error(BalanceNotZeroErr, AccountBanking."No.", AccountBanking.Balance);
        end;

        Entry.Init();
        Entry."Account No." := AccountBanking."No.";
        Entry."Account Name" := AccountBanking.Name;
        Entry."Member No." := AccountBanking."Member No.";
        Entry."Old Status" := AccountBanking.Status;
        Entry."New Status" := NewStatus;
        Entry.Reason := NewReason;
        Entry."Changed By" := CopyStr(UserId(), 1, MaxStrLen(Entry."Changed By"));
        Entry."Changed At" := CurrentDateTime();
        Entry.Insert();

        AccountBanking.Status := NewStatus;
        AccountBanking.Modify(true);
    end;
}
