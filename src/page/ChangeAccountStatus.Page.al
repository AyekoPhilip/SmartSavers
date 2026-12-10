page 50875 "Change Account Status"
{
    Caption = 'Change Account Status';
    PageType = StandardDialog;
    ApplicationArea = All;

    layout
    {
        area(content)
        {
            group(Account)
            {
                Caption = 'Account';
                field(AccountNo; AccountNo)
                {
                    Caption = 'Account No.';
                    Editable = false;
                    ApplicationArea = All;
                }
                field(AccountName; AccountName)
                {
                    Caption = 'Name';
                    Editable = false;
                    ApplicationArea = All;
                }
                field(CurrentStatus; CurrentStatus)
                {
                    Caption = 'Current Status';
                    Editable = false;
                    ApplicationArea = All;
                }
                field(CurrentBlocked; CurrentBlocked)
                {
                    Caption = 'Current Blocked';
                    Editable = false;
                    ApplicationArea = All;
                }
            }
            group(Change)
            {
                Caption = 'Change';
                field(NewStatus; NewStatus)
                {
                    Caption = 'New Status';
                    ToolTip = 'Specifies the status to give the account.';
                    ShowMandatory = true;
                    ApplicationArea = All;

                    trigger OnValidate()
                    begin
                        case NewStatus of
                            NewStatus::Active:
                                NewBlocked := NewBlocked::" ";
                            NewStatus::Withdrawn:
                                NewBlocked := NewBlocked::All;
                        end;
                    end;
                }
                field(NewBlocked; NewBlocked)
                {
                    Caption = 'Blocked';
                    ToolTip = 'Specifies how the account is blocked after the change. Active clears it and Withdrawn sets it to All; you can still change it.';
                    ApplicationArea = All;
                }
                field(Reason; Reason)
                {
                    Caption = 'Reason';
                    ToolTip = 'Specifies why the status is being changed. It is saved in the account''s status history.';
                    ShowMandatory = true;
                    MultiLine = true;
                    ApplicationArea = All;
                }
            }
        }
    }

    var
        AccountNo: Code[20];
        AccountName: Text[150];
        CurrentStatus: Enum "MemberStatus";
        NewStatus: Enum "MemberStatus";
        CurrentBlocked: Enum "Vendor Blocked";
        NewBlocked: Enum "Vendor Blocked";
        Reason: Text[250];

    procedure SetAccount(AccountBanking: Record "Account Banking")
    begin
        AccountNo := AccountBanking."No.";
        AccountName := AccountBanking.Name;
        CurrentStatus := AccountBanking.Status;
        NewStatus := AccountBanking.Status;
        CurrentBlocked := AccountBanking.Blocked;
        NewBlocked := AccountBanking.Blocked;
    end;

    procedure SetCreditAccount(AccountCredit: Record "Account Credit")
    begin
        AccountNo := AccountCredit."No.";
        AccountName := AccountCredit.Name;
        CurrentStatus := AccountCredit.Status;
        NewStatus := AccountCredit.Status;
        CurrentBlocked := AccountCredit.Blocked;
        NewBlocked := AccountCredit.Blocked;
    end;

    procedure GetNewStatus(): Enum "MemberStatus"
    begin
        exit(NewStatus);
    end;

    procedure GetNewBlocked(): Enum "Vendor Blocked"
    begin
        exit(NewBlocked);
    end;

    procedure GetReason(): Text[250]
    begin
        exit(Reason);
    end;
}
